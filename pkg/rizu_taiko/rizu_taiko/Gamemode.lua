local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu_taiko.Input")
local Preparation = require("rizu_taiko.Preparation")
local ReplayBase = require("rizu_taiko.ReplayBase")

---@class rizu_taiko.Gamemode : rizu.gameplay.Gamemode
local TaikoGamemode = Gamemode + {}

TaikoGamemode.name = "taiko"
TaikoGamemode.ReplayBase = ReplayBase
TaikoGamemode.bindings = Input.bindings
TaikoGamemode.renderer = "rizu_taiko.osu.OsuTaikoRenderer"
TaikoGamemode.osu_skin_key = "osu/1taiko"

---@param chart chart.Chart
---@param base rizu_taiko.ReplayBase
function TaikoGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu_taiko.Input
function TaikoGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu_taiko.Engine
function TaikoGamemode:createEngine()
	return require("rizu_taiko.Engine")()
end

return TaikoGamemode
