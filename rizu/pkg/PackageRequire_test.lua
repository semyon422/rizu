local Package = require("rizu.pkg.Package")
local PackageLoader = require("rizu.pkg.PackageLoader")
local PackageRequire = require("rizu.pkg.PackageRequire")
local Gamemodes = require("rizu.gameplay.Gamemodes")

local test = {}

---@param t testing.T
function test.registers_playable_modes_without_overriding_official_modes(t)
	local loader = PackageLoader()
	local taiko = Gamemodes.taiko
	rawset(Gamemodes, "taiko", nil)
	taiko.saves_scores = true
	loader.packages.example = Package({name = "example", types = {gamemode = "rizu_taiko.Gamemode"}})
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
	t:eq(taiko.saves_scores, false)
	t:eq(mania.saves_scores, true)
	t:eq(Gamemodes.mania, mania)
end

---@param t testing.T
function test.user_package_cannot_enable_score_submission(t)
	local loader = PackageLoader()
	local mode = Gamemodes.mania
	rawset(Gamemodes, "mania", nil)
	loader.packages.rizu_mania = Package({name = "rizu_mania", types = {gamemode = "rizu_mania.Gamemode"}})
	loader.dirs.rizu_mania = "pkg_mount/1"
	PackageRequire():require(loader)
	local registered = Gamemodes.mania
	Gamemodes.mania = mode
	t:eq(registered, nil)
end

return test
