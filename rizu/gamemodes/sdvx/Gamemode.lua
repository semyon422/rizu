local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu.gamemodes.sdvx.Input")
local Preparation = require("rizu.gamemodes.sdvx.Preparation")
local ReplayBase = require("rizu.gamemodes.sdvx.ReplayBase")

---@class rizu.gamemodes.sdvx.Gamemode : rizu.gameplay.Gamemode
local SdvxGamemode = Gamemode + {}

SdvxGamemode.name = "sdvx"
SdvxGamemode.ReplayBase = ReplayBase
SdvxGamemode.bindings = Input.bindings
SdvxGamemode.renderer = "rizu.gamemodes.sdvx.render.SdvxRenderer"

---@param chart chart.Chart
---@param base rizu.gamemodes.sdvx.ReplayBase
function SdvxGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu.gamemodes.sdvx.Input
function SdvxGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu.gamemodes.sdvx.Engine
function SdvxGamemode:createEngine()
	return require("rizu.gamemodes.sdvx.Engine")()
end

return SdvxGamemode
