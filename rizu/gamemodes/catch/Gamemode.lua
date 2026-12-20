local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu.gamemodes.catch.Input")
local Preparation = require("rizu.gamemodes.catch.Preparation")
local ReplayBase = require("rizu.gamemodes.catch.ReplayBase")

---@class rizu.gamemodes.catch.Gamemode : rizu.gameplay.Gamemode
local CatchGamemode = Gamemode + {}

CatchGamemode.name = "catch"
CatchGamemode.ReplayBase = ReplayBase
CatchGamemode.bindings = Input.bindings
CatchGamemode.renderer = "rizu.gamemodes.catch.osu.OsuFruitsRenderer"
CatchGamemode.osu_skin_key = "osu/1fruits"

---@param chart chart.Chart
---@param base rizu.gamemodes.catch.ReplayBase
function CatchGamemode:prepare(chart, base, meta)
	return Preparation.compute(chart, base, meta)
end

---@param bindings table?
---@return rizu.gamemodes.catch.Input
function CatchGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu.gamemodes.catch.Engine
function CatchGamemode:createEngine()
	return require("rizu.gamemodes.catch.Engine")()
end

return CatchGamemode
