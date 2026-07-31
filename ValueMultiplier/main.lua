--                       VALUE MULTIPLIER  (v1)
--                       author: TheFaultyWizard

assert(SMODS.current_mod, "Value Multiplier must be loaded through Steamodded")

local FW_MOD = SMODS.current_mod

----------------------------------------------------------------------
-- SECTION 1: small helpers
----------------------------------------------------------------------

local function fw_cfg()
	return FW_MOD.config or {}
end


local function snap(value, step)
    if type(value) ~= "number" then return 1 end
    return math.floor(value / step + 0.5) * step
end

local JOKER_BLACKLIST = {
    -- Examples:
    -- j_blueprint = true,
    -- j_brainstorm = true,
}

local CONSUMABLE_BLACKLIST = {
    c_death = true,
    -- c_fool = true,
    -- c_cryptid = true,
}

local function get_card_key(card)
    return card
        and card.config
        and card.config.center
        and card.config.center.key
end


-- Every multiplier defaults to 1 (no-op) so the mod does nothing until
-- a slider is actually moved, and so we can skip the (non-trivial)
-- manipulate() call entirely when it would be a no-op anyway.
local function fw_should_apply(mult)
	return type(mult) == "number" and mult ~= 1
end

FW_MOD.calculate = function(self, context)
	if not (context and context.end_of_round and context.main_eval) then return end

	local cfg = fw_cfg()

	local joker_mult = snap(cfg.joker_mult, 0.1)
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

	local held_mult = snap(cfg.held_consumable_mult, 0.1)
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
	    local spawn_mult = snap(fw_cfg().consumable_spawn_mult, 0.5)
		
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
		local trig_mult = snap(fw_cfg().triggered_card_mult, 0.05)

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
	return { n = G.UIT.R, config = { align = "cm", padding = 0.02 }, nodes = {
		{ n = G.UIT.T, config = { text = text, scale = 0.3, colour = G.C.UI.TEXT_LIGHT } },
	} }
end

local function fw_slider(cfg, lbl, key, lo, hi, step, dp)
	return create_slider({
		label = lbl, w = 4, h = 0.3, label_scale = 0.26, text_scale = 0.24,
		ref_table = cfg, ref_value = key,
		min = lo, max = hi, step = step,
		decimal_places = dp or 1,
	})
end

FW_MOD.config_tab = function()
	local cfg = FW_MOD.config

	return {
		n = G.UIT.ROOT,
		config = { align = "cm", padding = 0.02, colour = G.C.CLEAR },
		nodes = {
			fw_label_row("Joker value multiplier (applied at round end):"),
			{ n = G.UIT.R, config = { align = "cm", padding = 0.06 }, nodes = {
				fw_slider(cfg, "x Joker stats / round", "joker_mult", 0, 10, 0.1, 1),
			} },

			fw_label_row("Found consumable value multiplier (applied on spawn):"),
			{ n = G.UIT.R, config = { align = "cm", padding = 0.06 }, nodes = {
				fw_slider(cfg, "x Consumable stats / spawn", "consumable_spawn_mult", 0.5, 10, 0.5, 1),
			} },

			fw_label_row("Held consumable value multiplier (applied at round end):"),
			{ n = G.UIT.R, config = { align = "cm", padding = 0.06 }, nodes = {
				fw_slider(cfg, "x Held consumable stats / round", "held_consumable_mult", 0, 10, 0.1, 1),
			} },

			fw_label_row("Triggered playing-card value multiplier (applied on scoring):"),
			{ n = G.UIT.R, config = { align = "cm", padding = 0.06 }, nodes = {
				fw_slider(cfg, "x Playing-card stats / trigger", "triggered_card_mult", 0.5, 2, 0.05, 2),
			} },
		},
	}
end
