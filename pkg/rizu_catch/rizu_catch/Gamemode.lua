local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu_catch.Input")
local Preparation = require("rizu_catch.Preparation")
local ReplayBase = require("rizu_catch.ReplayBase")

---@class rizu_catch.Gamemode : rizu.gameplay.Gamemode
local CatchGamemode = Gamemode + {}

CatchGamemode.name = "catch"
CatchGamemode.ReplayBase = ReplayBase
CatchGamemode.bindings = Input.bindings
CatchGamemode.renderer = "rizu_catch.osu.OsuFruitsRenderer"
CatchGamemode.osu_skin_key = "osu/1fruits"

---@param chart chart.Chart
---@param base rizu_catch.ReplayBase
function CatchGamemode:prepare(chart, base, meta)
	return Preparation.compute(chart, base, meta)
end

---@param bindings table?
---@return rizu_catch.Input
function CatchGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu_catch.Engine
function CatchGamemode:createEngine()
	return require("rizu_catch.Engine")()
end

return CatchGamemode
