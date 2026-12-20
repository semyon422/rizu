---@type {[string]: rizu.gameplay.Gamemode}
local Gamemodes = {
	mania = require("rizu.gamemodes.mania.Gamemode"),
	osu = require("rizu.gamemodes.osu.Gamemode"),
	taiko = require("rizu.gamemodes.taiko.Gamemode"),
	catch = require("rizu.gamemodes.catch.Gamemode"),
	sdvx = require("rizu.gamemodes.sdvx.Gamemode"),
}

return Gamemodes
