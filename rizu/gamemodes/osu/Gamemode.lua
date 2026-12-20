local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu.gamemodes.osu.Input")
local Preparation = require("rizu.gamemodes.osu.Preparation")
local ReplayBase = require("rizu.gamemodes.osu.ReplayBase")

---@class rizu.gamemodes.osu.Gamemode : rizu.gameplay.Gamemode
local AimGamemode = Gamemode + {}

AimGamemode.name = "osu"
AimGamemode.ReplayBase = ReplayBase
AimGamemode.bindings = Input.bindings
AimGamemode.renderer = "rizu.gamemodes.osu.osu.OsuAimRenderer"
AimGamemode.osu_skin_key = "osu/1osu"
AimGamemode.resource_paths = {"userdata/hitsounds", "resources/aim/hitsounds"}
AimGamemode.uses_pointer = true

---@param chart chart.Chart
---@param base rizu.gamemodes.osu.ReplayBase
function AimGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu.gamemodes.osu.Input
function AimGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu.gamemodes.osu.Engine
function AimGamemode:createEngine()
	return require("rizu.gamemodes.osu.Engine")()
end

return AimGamemode
