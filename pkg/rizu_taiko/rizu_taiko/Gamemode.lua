local Gamemode = require("rizu.gameplay.Gamemode")
local Preparation = require("rizu_taiko.Preparation")
local ReplayBase = require("rizu_taiko.ReplayBase")

---@class rizu_taiko.Gamemode : rizu.gameplay.Gamemode
local TaikoGamemode = Gamemode + {}

TaikoGamemode.name = "taiko"
TaikoGamemode.ReplayBase = ReplayBase
TaikoGamemode.renderer = "rizu_taiko.osu.OsuTaikoRenderer"
TaikoGamemode.osu_skin_key = "osu/1taiko"

---@param ctx sea.ComputeContext
---@param replay_base rizu_taiko.ReplayBase
function TaikoGamemode:prepare(ctx, replay_base)
	Preparation.compute(ctx, replay_base)
end

---@return rizu_taiko.Input
function TaikoGamemode:createInput()
	return require("rizu_taiko.Input")()
end

---@return rizu_taiko.Engine
function TaikoGamemode:createEngine()
	return require("rizu_taiko.Engine")()
end

return TaikoGamemode
