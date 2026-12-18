---@type {[string]: rizu.gameplay.Gamemode}
local Gamemodes = {
	mania = require("rizu.gameplay.mania.Gamemode"),
	taiko = require("rizu.gameplay.taiko.Gamemode"),
}

return Gamemodes
