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

local function fw_get_num(key, default)
	local value = tonumber(FW_MOD.config[key])

	if not value then
		return default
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

local FW_OPERATOR_OPTIONS = {
    "+",
    "X",
    "^",
    "Hyper",
}

local FW_OPERATOR_VALUES = {
    "+",
    "X",
    "^",
    "hyper",
}

local function fw_get_operator(key)
    local op = FW_MOD.config[key]

    if op == "+" or op == "X" or op == "^" or op == "hyper" then
        return op
    end

    return "X"
end

local function fw_make_manipulation(op_key, value_key, extra)
    local op = fw_get_operator(op_key)
    local value = fw_get_mult(value_key)

    if not fw_should_apply(value) then
        return nil
    end

    -- Spectrallib's "hyper" type does NOT take a plain BigNumber as `value`.
    -- Its handler (Cryptlib/manipulate.lua) requires:
    --   type(args.value) == "table" and args.value.arrows and args.value.height
    -- and it only runs at all if Talisman is loaded (Spectrallib.can_mods_load
    -- ("Talisman")), converting `height` to a BigNumber internally itself via
    -- to_big(). Passing a raw to_big(value) here (as before) doesn't match
    -- that shape, so Spectrallib's hyper handler silently no-ops -- and calling
    -- our own to_big() when Talisman isn't installed would crash outright,
    -- since `to_big` is a global Talisman injects (it doesn't exist otherwise).
    if op == "hyper" then
        if not (Spectrallib and Spectrallib.can_mods_load and Spectrallib.can_mods_load("Talisman")) then
            -- Talisman isn't loaded, so hyper operations aren't possible.
            -- Skip instead of erroring.
            return nil
        end

        value = {
            arrows = fw_get_num("hyper_arrows", 2), -- 1 = pow, 2 = tetration, 3 = pentation, ...
            height = value, -- Spectrallib converts this to a BigNumber itself
        }
    end

    local payload = {
        type = op,
        value = value,
    }

    if extra then
        for k, v in pairs(extra) do
            payload[k] = v
        end
    end

    return payload
end

FW_MOD.calculate = function(self, context)
	if not (context and context.end_of_round and context.main_eval) then return end

	local cfg = fw_cfg()

	local joker_payload = fw_make_manipulation(
	    "joker_operator",
	    "joker_mult",
	    {
	        no_deck_effects = true,
	    }
	)

	if joker_payload and G.jokers and G.jokers.cards then
	    for _, jkr in ipairs(G.jokers.cards) do
	        local key = get_card_key(jkr)

	        if not JOKER_BLACKLIST[key] then
	            pcall(Spectrallib.manipulate, jkr, joker_payload)
	        end
	    end
	end

	local held_payload = fw_make_manipulation(
	    "held_consumable_operator",
	    "held_consumable_mult",
	    { no_deck_effects = true }
	)
	
	if held_payload and G.consumeables and G.consumeables.cards then
	    for _, cons in ipairs(G.consumeables.cards) do
	        local key = get_card_key(cons)
		
	        if not CONSUMABLE_BLACKLIST[key] then
	            pcall(Spectrallib.manipulate, cons, held_payload)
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

        local payload = fw_make_manipulation(
            "consumable_spawn_operator",
            "consumable_spawn_mult",
            {
                dont_stack = true,
                no_deck_effects = true,
            }
        )

        if payload and not CONSUMABLE_BLACKLIST[key] then
            pcall(Spectrallib.manipulate, card, payload)
        end
    end

    return card
end



local fw_eval_card_ref = eval_card

function eval_card(card, context)
    if context
    and context.cardarea == G.play
    and context.main_scoring then

        local payload = fw_make_manipulation(
            "triggered_card_operator",
            "triggered_card_mult",
            {
                dont_stack = false,
                no_deck_effects = true,
            }
        )

        if payload then
            pcall(Spectrallib.manipulate, card, payload)
        end
    end

    return fw_eval_card_ref(card, context)
end



local function fw_label_row(text)
	return {
		n = G.UIT.R,
		config = { align = "cm", padding = 0.04 },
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

-- Fixed width so every row's label takes up the same horizontal space.
-- Without this, rows with longer labels (e.g. "Held consumable stats / round")
-- push their input/selector further right than short-label rows, and since
-- every row is separately center-aligned within the ROOT, the inputs/selectors
-- end up staggered instead of forming a clean column.
local FW_LABEL_W = 3.6

local function fw_label(text)
	return {
		n = G.UIT.C,
		config = {
			align = "cm",
			minw = FW_LABEL_W,
			padding = 0.05
		},
		nodes = {
			{
				n = G.UIT.T,
				config = {
					text = text,
					scale = 0.26,
					colour = G.C.UI.TEXT_LIGHT
				}
			}
		}
	}
end


local FW_INPUTS = {}

local function fw_number_input(cfg, key, default)
	if FW_INPUTS[key] == nil then
		FW_INPUTS[key] = tostring(cfg[key] or default or 1)
	end

	return create_text_input({
		w = 2,
		h = 0.26,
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

-- Balatro's engine invokes option-cycle callbacks as G.FUNCS[opt_callback]{...},
-- i.e. opt_callback MUST be a string key into G.FUNCS, not a Lua closure.
-- Passing a function directly causes G.FUNCS[<function>] to resolve to nil,
-- which then gets called and crashes with "attempt to call a nil value".
-- We register one shared callback and tag each cycle's config with which
-- config key it should write to via a custom `fw_key` field (arbitrary
-- extra fields on the args table survive and get handed back as cycle_config).
G.FUNCS.fw_operator_cycle = function(args)
    args = args or {}
    local cycle_config = args.cycle_config

    if not (cycle_config and cycle_config.fw_key) then return end
    if not FW_MOD.config then return end

    FW_MOD.config[cycle_config.fw_key] = FW_OPERATOR_VALUES[args.to_key]
end

local function fw_operator_selector(cfg, key)
    local current = 2

    for i, v in ipairs(FW_OPERATOR_VALUES) do
        if cfg[key] == v then
            current = i
            break
        end
    end

    return create_option_cycle({
        options = FW_OPERATOR_OPTIONS,
        current_option = current,
        w = 2,
        h = 0.26,
        scale = 0.8,
        text_scale = 0.3,
        no_pips = true, -- the dot indicators under the cycle add extra
                         -- vertical space per row and aren't needed here

        opt_callback = "fw_operator_cycle",
        fw_key = key,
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


local function fw_text_row(cfg, label, value_key, default)
    return {
        n = G.UIT.R,
        config = {
            align = "cm",
            padding = 0.015
        },
        nodes = {
            fw_label(label),
            fw_number_input(cfg, value_key, default),
        }
    }
end


local function fw_operator_row(cfg, label, operator_key)
    return {
        n = G.UIT.R,
        config = {
            align = "cm",
            padding = 0.015
        },
        nodes = {
            fw_label(label),
            {
                -- Nudge the selector left; offset shifts the drawn
                -- position without disturbing the row's layout/alignment.
                n = G.UIT.C,
                config = { offset = { x = -0.4, y = 0 } },
                nodes = { fw_operator_selector(cfg, operator_key) }
            },
        }
    }
end


FW_MOD.config_tab = function()
	local cfg = FW_MOD.config

	return {
		n = G.UIT.ROOT,
		config = {
			align = "cm",
			padding = 0.15, -- still a bit roomier than stock, but not as tall
			minw = FW_LABEL_W + 5, -- gives the whole box a bit more overall width
			colour = G.C.CLEAR
		},
		nodes = {
			fw_label_row("Enter multipliers manually (up to 3 decimals):"),

			-- All number inputs first
			fw_text_row(cfg, "Joker stats / round", "joker_mult"),
			fw_text_row(cfg, "Consumable stats / spawn", "consumable_spawn_mult"),
			fw_text_row(cfg, "Held consumable stats / round", "held_consumable_mult"),
			fw_text_row(cfg, "Playing-card stats / trigger", "triggered_card_mult"),

			fw_label_row("Choose operators:"),

			-- Then all operator selectors below
			fw_operator_row(cfg, "Joker stats / round", "joker_operator"),
			fw_operator_row(cfg, "Consumable stats / spawn", "consumable_spawn_operator"),
			fw_operator_row(cfg, "Held consumable stats / round", "held_consumable_operator"),
			fw_operator_row(cfg, "Playing-card stats / trigger", "triggered_card_operator"),

			fw_label_row("Hyper power (only used by the 'Hyper' operator, requires Talisman):"),
			fw_text_row(cfg, "Arrows (1=pow, 2=tetration, 3=pentation...)", "hyper_arrows", 2),

			{
				n = G.UIT.R,
				config = {
					align = "cm",
					padding = 0.05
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