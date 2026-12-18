local Gamemode = require("rizu.gameplay.Gamemode")
local Preparation = require("rizu_catch.Preparation")
local ReplayBase = require("rizu_catch.ReplayBase")

---@class rizu_catch.Gamemode : rizu.gameplay.Gamemode
local CatchGamemode = Gamemode + {}

CatchGamemode.name = "catch"
CatchGamemode.ReplayBase = ReplayBase
CatchGamemode.renderer = "rizu_catch.osu.OsuFruitsRenderer"
CatchGamemode.osu_skin_key = "osu/1fruits"

---@param ctx sea.ComputeContext
---@param replay_base rizu_catch.ReplayBase
function CatchGamemode:prepare(ctx, replay_base)
	Preparation.compute(ctx, replay_base)
end

---@return rizu_catch.Input
function CatchGamemode:createInput()
	return require("rizu_catch.Input")()
end

---@return rizu_catch.Engine
function CatchGamemode:createEngine()
	return require("rizu_catch.Engine")()
end

return CatchGamemode
