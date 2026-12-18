local Package = require("rizu.pkg.Package")
local PackageLoader = require("rizu.pkg.PackageLoader")
local PackageRequire = require("rizu.pkg.PackageRequire")
local Gamemodes = require("rizu.gameplay.Gamemodes")

local test = {}

---@param t testing.T
function test.registers_playable_modes_without_overriding_builtins(t)
	local loader = PackageLoader()
	local taiko = Gamemodes.taiko
	rawset(Gamemodes, "taiko", nil)
	loader.packages.example = Package({name = "example", types = {gamemode = "rizu.gameplay.taiko.Gamemode"}})
	---@type rizu.gameplay.Gamemode
	local duplicate = require("rizu.gameplay.Gamemode") + {}
	duplicate.name = "mania"
	duplicate.ReplayBase = taiko.ReplayBase
	duplicate.renderer = taiko.renderer
	rawset(package.loaded, "example.Duplicate", duplicate)
	loader.packages.invalid = Package({name = "invalid", types = {gamemode = "example.Duplicate"}})
	local mania = Gamemodes.mania
	PackageRequire():require(loader)
	rawset(package.loaded, "example.Duplicate", nil)
	t:eq(Gamemodes.taiko, taiko)
	t:eq(Gamemodes.mania, mania)
end

return test
