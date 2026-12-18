local Gamemode = require("rizu.gameplay.Gamemode")
local Preparation = require("rizu_osu.Preparation")
local ReplayBase = require("rizu_osu.ReplayBase")

---@class rizu_osu.Gamemode : rizu.gameplay.Gamemode
local AimGamemode = Gamemode + {}

AimGamemode.name = "osu"
AimGamemode.ReplayBase = ReplayBase
AimGamemode.renderer = "rizu_osu.osu.OsuAimRenderer"
AimGamemode.osu_skin_key = "osu/1osu"
AimGamemode.hitsounds = "resources/aim/hitsounds"
AimGamemode.uses_pointer = true

---@param ctx sea.ComputeContext
---@param replay_base rizu_osu.ReplayBase
function AimGamemode:prepare(ctx, replay_base)
	Preparation.compute(ctx, replay_base)
end

---@return rizu_osu.Input
function AimGamemode:createInput()
	return require("rizu_osu.Input")()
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
