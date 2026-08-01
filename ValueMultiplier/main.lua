--                       VALUE MULTIPLIER  (v1)
--                       author: TheFaultyWizard

assert(SMODS.current_mod, "Value Multiplier must be loaded through Steamodded")

local FW_MOD = SMODS.current_mod


local function fw_cfg()
	return FW_MOD.config or {}
end


local function fw_get_mult(key)
	local value = tonumber(FW_MOD.config[key])

	if not value then
		return 1
	end

	return value
end

local JOKER_BLACKLIST = {
    j_credit_card = true,
}

local CONSUMABLE_BLACKLIST = {
    c_death = true,
}

local function get_card_key(card)
    return card
        and card.config
        and card.config.center
        and card.config.center.key
end


local function fw_should_apply(mult)
	return type(mult) == "number" and mult ~= 1
end

FW_MOD.calculate = function(self, context)
	if not (context and context.end_of_round and context.main_eval) then return end

	local cfg = fw_cfg()

	local joker_mult = fw_get_mult("joker_mult")
	if fw_should_apply(joker_mult) and G.jokers and G.jokers.cards then
	    for _, jkr in ipairs(G.jokers.cards) do
	        local key = get_card_key(jkr)

	        if not JOKER_BLACKLIST[key] then
	            pcall(Spectrallib.manipulate, jkr, {
	                type = "X",
	                value = joker_mult,
	                no_deck_effects = true,
	            })
	        end
	    end
	end

	local held_mult = fw_get_mult("held_consumable_mult")
	if fw_should_apply(held_mult) and G.consumeables and G.consumeables.cards then
	    for _, cons in ipairs(G.consumeables.cards) do
	        local key = get_card_key(cons)

	        if not CONSUMABLE_BLACKLIST[key] then
	            pcall(Spectrallib.manipulate, cons, {
	                type = "X",
	                value = held_mult,
	                no_deck_effects = true,
	            })
	        end
	    end
	end
end


local fw_create_card_ref = SMODS.create_card
function SMODS.create_card(t)
	t = t or {}
	local card = fw_create_card_ref(t)

	if card and card.ability and card.ability.consumeable then
	    local key = get_card_key(card)
	    local spawn_mult = fw_get_mult("consumable_spawn_mult")
		
	    if fw_should_apply(spawn_mult) and not CONSUMABLE_BLACKLIST[key] then
	        pcall(Spectrallib.manipulate, card, {
	            type = "X",
	            value = spawn_mult,
	            dont_stack = true,
	            no_deck_effects = true,
	        })
	    end
	end

	return card
end



local fw_eval_card_ref = eval_card

function eval_card(card, context)
	if context and context.cardarea == G.play and context.main_scoring then
		local trig_mult = fw_get_mult("triggered_card_mult")

		if fw_should_apply(trig_mult) then
			pcall(Spectrallib.manipulate, card, {
				type = "X",
				value = trig_mult,
				dont_stack = false,
				no_deck_effects = true,
			})
		end
	end

	return fw_eval_card_ref(card, context)
end



local function fw_label_row(text)
	return {
		n = G.UIT.R,
		config = { align = "cm", padding = 0.02 },
		nodes = {
			{
				n = G.UIT.T,
				config = {
					text = text,
					scale = 0.3,
					colour = G.C.UI.TEXT_LIGHT
				}
			},
		}
	}
end


local FW_INPUTS = {}


local FW_INPUTS = {}

local function fw_number_input(cfg, key)
	if FW_INPUTS[key] == nil then
		FW_INPUTS[key] = tostring(cfg[key] or 1)
	end

	return create_text_input({
		w = 2,
		h = 0.3,
		text_scale = 0.25,

		ref_table = FW_INPUTS,
		ref_value = key,

		extended_corpus = "0123456789.-",

		callback = function()
			local val = FW_INPUTS[key]

			if not val then return end

			val = tostring(val)

			-- Fix Balatro's weird font zero variants
			val = string.gsub(val, "o", "0")
			val = string.gsub(val, "O", "0")

			-- Remove anything invalid just in case
			val = string.gsub(val, "[^%d%.%-]", "")

			FW_INPUTS[key] = val
		end
	})
end


local function fw_save_inputs()
	for key, value in pairs(FW_INPUTS) do
		value = tostring(value)

		value = string.gsub(value, "o", "0")
		value = string.gsub(value, "O", "0")

		local num = tonumber(value)

		if num then
			FW_MOD.config[key] = math.floor(num * 1000 + 0.5) / 1000
		end
	end

	SMODS.save_mod_config(FW_MOD)
end


G.FUNCS.fw_save_values = function()
	fw_save_inputs()
end


local function fw_input_row(cfg, label, key)
	return {
		n = G.UIT.R,
		config = {
			align = "cm",
			padding = 0.06
		},
		nodes = {
			{
				n = G.UIT.T,
				config = {
					text = label,
					scale = 0.26,
					colour = G.C.UI.TEXT_LIGHT
				}
			},
			fw_number_input(cfg, key),
		}
	}
end


FW_MOD.config_tab = function()
	local cfg = FW_MOD.config

	return {
		n = G.UIT.ROOT,
		config = {
			align = "cm",
			padding = 0.02,
			colour = G.C.CLEAR
		},
		nodes = {
			fw_label_row("Enter multipliers manually (up to 3 decimals):"),

			fw_input_row(
				cfg,
				"x Joker stats / round",
				"joker_mult"
			),

			fw_input_row(
				cfg,
				"x Consumable stats / spawn",
				"consumable_spawn_mult"
			),

			fw_input_row(
				cfg,
				"x Held consumable stats / round",
				"held_consumable_mult"
			),

			fw_input_row(
				cfg,
				"x Playing-card stats / trigger",
				"triggered_card_mult"
			),

			{
				n = G.UIT.R,
				config = {
					align = "cm",
					padding = 0.1
				},
				nodes = {
					{
						n = G.UIT.C,
						config = {
							align = "cm",
							minw = 2,
							minh = 0.5,
							button = "fw_save_values",
							hover = true,
							shadow = true,
							colour = G.C.BLUE
						},
						nodes = {
							{
								n = G.UIT.T,
								config = {
									text = "Save",
									scale = 0.3,
									colour = G.C.UI.TEXT_LIGHT
								}
							}
						}
					}
				}
			}
		},
	}
end