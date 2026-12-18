local class = require("class")

---@class rizu.PackageRequire
---@operator call: rizu.PackageRequire
local PackageRequire = class()

---@param pkg rizu.Package
---@param directory string
local function registerGamemode(pkg, directory)
	local modes = require("rizu.gameplay.Gamemodes")
	---@type rizu.gameplay.Gamemode
	local mode = require(pkg.types.gamemode)
	if modes[mode.name] == mode then return end
	assert(type(mode.name) == "string" and not modes[mode.name], "Invalid or duplicate gamemode name")
	if mode.saves_scores then
		assert(pkg.official and pkg.name == "rizu_mania" and mode.name == "mania", "Only official Mania can submit scores")
		assert(type(mode.createScoreSaver) == "function", "Missing score saver")
	end
	assert(type(mode.renderer) == "string" or type(mode.createRenderer) == "function" and mode.builtin_skin, "Missing renderer")
	assert(type(mode.ReplayBase) == "table", "Missing replay base")
	if mode.hitsounds then
		mode.resource_paths = {unpack(mode.resource_paths)}
		table.insert(mode.resource_paths, directory .. "/" .. mode.hitsounds)
	end
	modes[mode.name] = mode
end

---@param loader rizu.PackageLoader
function PackageRequire:require(loader)
	for _, pkg in ipairs(loader:getPackagesByType("gamemode")) do
		local ok, err = pcall(registerGamemode, pkg, loader.dirs[pkg.name])
		if not ok then
			print("Could not load gamemode " .. pkg.name .. ": " .. tostring(err))
		end
	end
	for _, pkg in ipairs(loader:getPackagesByType("require")) do
		require(pkg.types.require)
	end
end

return PackageRequire
