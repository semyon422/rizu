local Gamemode = require("rizu.gameplay.Gamemode")
local Settings = require("rizu.config.Settings")
local ReplayBase = require("sea.replays.ReplayBase")

---@class rizu.gamemodes.mania.Gamemode : rizu.gameplay.Gamemode
local ManiaGamemode = Gamemode + {}

ManiaGamemode.name = "mania"
ManiaGamemode.ReplayBase = ReplayBase
ManiaGamemode.deferred_input = false
ManiaGamemode.resource_paths = {"userdata/hitsounds", "userdata/hitsounds/midi"}

ManiaGamemode.builtin_skin = {
	path = "builtin/mania", name = "Rizu Default", author = "Rizu", format = "builtin",
	gamemode = "mania", config_path = "base/rizu_mania.skin-config.json",
}

ManiaGamemode.osu_skin_per_input = true

---@param game rizu.game.GameController
---@param skin rizu.skin.Skin?
---@param input_mode string
---@param screen rizu.skin.Screen
---@param config rizu.skin.SkinConfig
---@param config_path string
---@return rizu.gameplay.views.PlayfieldRenderer
function ManiaGamemode:createRenderer(game, skin, input_mode, screen, config, config_path)
	if skin and skin.format == "osu" then
		return require("rizu.gamemodes.mania.osu.OsuManiaRenderer")(game, skin, input_mode, config, config_path, screen)
	end
	return require("rizu.gamemodes.mania.render.ManiaPlayfieldRenderer")(game, input_mode, screen, config, config_path)
end

---@param source sea.ReplayBase
---@return sea.ReplayBase
function ManiaGamemode:createReplayBase(source)
	local base = ReplayBase()
	base:importReplayBase(source)
	return base
end

---@param chart chart.Chart
---@param meta sea.Chartmeta
---@param replay_base sea.ReplayBase
---@param config rizu.GameplayChartConfig
function ManiaGamemode:prepare(chart, replay_base, meta, config)
	local ctx = require("sea.compute.ComputeContext")()
	ctx.chart, ctx.chartmeta = chart, meta
	ctx:applyModifierReorder(replay_base)
	ctx:computeBase(replay_base)
	ctx:applyTempo(config.tempoFactor, config.primaryTempo)
	if config.autoKeySound then
		ctx:applyAutoKeysound()
	end
	if config.swapVelocityType then
		ctx:swapVelocityType()
	end
	return ctx.chartdiff, ctx.state, ctx.diffcalc_context, {
		modifiers = replay_base.modifiers,
		columns_order = replay_base.columns_order,
	}
end

---@param ctx sea.ComputeContext
---@param base sea.ReplayBase
---@param data {modifiers: sea.Modifier[], columns_order: integer[]?}
function ManiaGamemode:restore(ctx, base, data)
	setmetatable(ctx.chartdiff, require("sea.chart.Chartdiff"))
	ctx.diffcalc_context = require("chart.difficulty.DiffcalcContext")(ctx.chartdiff, ctx.chart, base.rate)
	base.modifiers = data.modifiers
	base.columns_order = data.columns_order
end

---@param settings rizu.config.Config
---@param base sea.ReplayBase
---@param meta sea.Chartmeta
function ManiaGamemode:configurePlay(settings, base, meta)
	require("rizu.gamemodes.mania.ScoringSettings").applyChart(settings, base, meta)
end

---@param input_config table
---@param input_mode string
---@return rizu.gamemodes.mania.Input
function ManiaGamemode:createInput(input_config, input_mode)
	return require("rizu.gamemodes.mania.Input")(input_config, input_mode)
end

---@return rizu.gamemodes.mania.Engine
function ManiaGamemode:createEngine()
	return require("rizu.gamemodes.mania.Engine")()
end

---@param engine rizu.gamemodes.mania.Engine
---@param replay_base sea.ReplayBase
---@param settings rizu.config.Config
function ManiaGamemode:configureEngine(engine, replay_base, settings)
	-- The accuracy source is the player's, not the replay's: watched replays are counted with it too.
	local accuracy = require("rizu.gamemodes.mania.ScoringSettings").getPickedAccuracy(settings)
	engine:setTimings(replay_base.timings, replay_base.subtimings, replay_base.healths, accuracy)
	engine:setTimingValues(replay_base.timing_values)
	engine:setNearest(replay_base.nearest)
	engine:setConst(replay_base.const)
	engine:setLongNoteShortening(settings:getNumber(Settings.keys.gameplay.long_note_shortening))
end

return ManiaGamemode
