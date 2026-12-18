local Gamemode = require("rizu.gameplay.Gamemode")
local Preparation = require("rizu_sdvx.Preparation")
local ReplayBase = require("rizu_sdvx.ReplayBase")

---@class rizu_sdvx.Gamemode : rizu.gameplay.Gamemode
local SdvxGamemode = Gamemode + {}

SdvxGamemode.name = "sdvx"
SdvxGamemode.ReplayBase = ReplayBase
SdvxGamemode.renderer = "rizu_sdvx.render.SdvxRenderer"

---@param ctx sea.ComputeContext
---@param replay_base rizu_sdvx.ReplayBase
function SdvxGamemode:prepare(ctx, replay_base)
	Preparation.compute(ctx, replay_base)
end

---@return rizu_sdvx.Input
function SdvxGamemode:createInput()
	return require("rizu_sdvx.Input")()
end

---@return rizu_sdvx.Engine
function SdvxGamemode:createEngine()
	return require("rizu_sdvx.Engine")()
end

return SdvxGamemode
