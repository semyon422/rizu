local path_util = require("path_util")
local aqua_pkg = require("pkg")
local class = require("class")
local json = require("json")
local Package = require("rizu.pkg.Package")

---@class rizu.PackageLoader
---@operator call: rizu.PackageLoader
local PackageLoader = class()

function PackageLoader:new()
	---@type {[string]: rizu.Package}
	self.packages = {}
	---@type {[string]: string}
	self.dirs = {}
	---@type {[string]: string}
	self.real_paths = {}
end

---@param fs fs.IFilesystem
---@param paths string[]
---@param real_paths {[string]: string}?
function PackageLoader:load(fs, paths, real_paths)
	self:new()
	for _, name in ipairs(fs:getDirectoryItems("pkg")) do
		local root = path_util.join("pkg", name)
		local data = fs:read(root .. "/pkg.json")
		if data then self:register(root, root, data, true) end
	end
	for _, path in ipairs(paths) do
		local root = self:lookupRootDir(fs, path)
		local data = root and fs:read(root .. "/pkg.json")
		if root and data then self:register(root, real_paths and real_paths[path], data, false) end
	end
end

function PackageLoader:addLua()
	local pkgs = self:getPackages()
	for _, pkg in ipairs(pkgs) do
		local path = self.dirs[pkg.name]
		aqua_pkg.add(path)
	end
	aqua_pkg.export_lua()
	if love and love.filesystem.setRequirePath then aqua_pkg.export_love() end
end

function PackageLoader:removeLua()
	local pkgs = self:getPackages()
	for _, pkg in ipairs(pkgs) do
		local path = self.dirs[pkg.name]
		aqua_pkg.remove(path)
	end
	aqua_pkg.export_lua()
	if love and love.filesystem.setRequirePath then aqua_pkg.export_love() end
end

---@return rizu.Package[]
function PackageLoader:getPackages()
	---@type rizu.Package[]
	local pkgs = {}
	for _, pkg in pairs(self.packages) do
		table.insert(pkgs, pkg)
	end
	table.sort(pkgs, function(a, b)
		if a.official ~= b.official then return a.official end
		return a.name < b.name
	end)
	return pkgs
end

---@param _type string
---@return rizu.Package[]
function PackageLoader:getPackagesByType(_type)
	---@type rizu.Package[]
	local pkgs = {}
	for _, pkg in ipairs(self:getPackages()) do
		if pkg.types[_type] then
			table.insert(pkgs, pkg)
		end
	end
	return pkgs
end

---@param root_path string
---@param real_path string?
---@param data string
---@param official boolean
---@private
function PackageLoader:register(root_path, real_path, data, official)
	local metadata_path = path_util.join(root_path, "pkg.json")

	local tbl, err = json.decode_safe(data)
	if not tbl then
		print(("package skipped, invalid %s (%s): %s"):format(metadata_path, tostring(real_path), err))
		return
	end

	local pkg = Package(tbl)
	pkg.official = official
	local name = pkg.name

	local existing_pkg = self.packages[name]
	if existing_pkg then
		print(("package '%s' duplicate:\n%s\n%s"):format(
			name,
			real_path,
			self.real_paths[name]
		))
		return
	end

	self.packages[name] = pkg
	self.dirs[name] = root_path
	self.real_paths[name] = real_path
end

---@param fs fs.IFilesystem
---@param dir string
---@return string?
---@private
function PackageLoader:lookupRootDir(fs, dir)
	local path = path_util.join(dir, "pkg.json")
	local info = fs:getInfo(path)
	if info and info.type == "file" then
		return dir
	end

	---@type string[]
	local items = fs:getDirectoryItems(dir)
	for _, item in ipairs(items) do
		local _dir = path_util.join(dir, item)
		local _path = path_util.join(dir, item, "pkg.json")
		local dir_info = fs:getInfo(_dir)
		local file_info = fs:getInfo(_path)
		if dir_info and dir_info.type == "directory" and file_info and file_info.type == "file" then
			return _dir
		end
	end
end

return PackageLoader
