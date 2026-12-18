local Gamemode = require("rizu.gameplay.Gamemode")
local Input = require("rizu_sdvx.Input")
local Preparation = require("rizu_sdvx.Preparation")
local ReplayBase = require("rizu_sdvx.ReplayBase")

---@class rizu_sdvx.Gamemode : rizu.gameplay.Gamemode
local SdvxGamemode = Gamemode + {}

SdvxGamemode.name = "sdvx"
SdvxGamemode.ReplayBase = ReplayBase
SdvxGamemode.bindings = Input.bindings
SdvxGamemode.renderer = "rizu_sdvx.render.SdvxRenderer"

---@param chart chart.Chart
---@param base rizu_sdvx.ReplayBase
function SdvxGamemode:prepare(chart, base)
	return Preparation.compute(chart, base)
end

---@param bindings table?
---@return rizu_sdvx.Input
function SdvxGamemode:createInput(bindings)
	return Input(bindings)
end

---@return rizu_sdvx.Engine
function SdvxGamemode:createEngine()
	return require("rizu_sdvx.Engine")()
end

return SdvxGamemode
