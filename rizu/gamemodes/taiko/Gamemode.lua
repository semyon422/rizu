local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu.gamemodes.taiko.Input")
local Preparation = require("rizu.gamemodes.taiko.Preparation")
local ReplayBase = require("rizu.gamemodes.taiko.ReplayBase")

---@class rizu.gamemodes.taiko.Gamemode : rizu.gameplay.Gamemode
local TaikoGamemode = Gamemode + {}

TaikoGamemode.name = "taiko"
TaikoGamemode.ReplayBase = ReplayBase
TaikoGamemode.bindings = Input.bindings
TaikoGamemode.renderer = "rizu.gamemodes.taiko.osu.OsuTaikoRenderer"
TaikoGamemode.osu_skin_key = "osu/1taiko"

---@param chart chart.Chart
---@param base rizu.gamemodes.taiko.ReplayBase
function TaikoGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu.gamemodes.taiko.Input
function TaikoGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu.gamemodes.taiko.Engine
function TaikoGamemode:createEngine()
	return require("rizu.gamemodes.taiko.Engine")()
end

return TaikoGamemode
