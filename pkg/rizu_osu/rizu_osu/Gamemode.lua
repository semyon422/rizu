local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu_osu.Input")
local Preparation = require("rizu_osu.Preparation")
local ReplayBase = require("rizu_osu.ReplayBase")

---@class rizu_osu.Gamemode : rizu.gameplay.Gamemode
local AimGamemode = Gamemode + {}

AimGamemode.name = "osu"
AimGamemode.ReplayBase = ReplayBase
AimGamemode.bindings = Input.bindings
AimGamemode.renderer = "rizu_osu.osu.OsuAimRenderer"
AimGamemode.osu_skin_key = "osu/1osu"
AimGamemode.hitsounds = "resources/aim/hitsounds"
AimGamemode.uses_pointer = true

---@param chart chart.Chart
---@param base rizu_osu.ReplayBase
function AimGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu_osu.Input
function AimGamemode:createInput(bindings)
	return Input(bindings)
end

---@param replay_base rizu_osu.ReplayBase?
---@return rizu_osu.Engine
function AimGamemode:createEngine(replay_base)
	local engine = require("rizu_osu.Engine")()
	-- Replays recorded before stacking or tracking existed are played without them.
	engine.stacking = not replay_base or replay_base:hasStacking()
	engine.tracking = not replay_base or replay_base:hasTracking()
	return engine
end

return AimGamemode
