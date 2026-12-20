local LoveFilesystem = require("fs.LoveFilesystem")
local class = require("class")
local PackageMounter = require("rizu.pkg.PackageMounter")
local PackageLoader = require("rizu.pkg.PackageLoader")
local PackageDownloader = require("rizu.pkg.PackageDownloader")
local PackageRequire = require("rizu.pkg.PackageRequire")

---@class rizu.PackageManager
---@operator call: rizu.PackageManager
---@field network rizu.NetworkService
local PackageManager = class()

PackageManager.pkgs_path = "userdata/pkg"

---@param network rizu.NetworkService
function PackageManager:new(network)
	self.network = assert(network, "network is required")
	self.mounter = PackageMounter()
	self.loader = PackageLoader()
	self.packageDownloader = PackageDownloader(self.pkgs_path, self.network)
	self.packageRequire = PackageRequire()
end

function PackageManager:load()
	self.mounter:unmount()
	self.mounter:mount(self.pkgs_path)
	self.loader:removeLua()
	self.loader:load(LoveFilesystem(), self.mounter.paths, self.mounter.real_paths)
	self.loader:addLua()
	self.packages = self.loader:getPackages()
	self.packageRequire:require(self.loader)
end

---@return rizu.Package[]
function PackageManager:getPackages()
	return self.packages
end

---@return rizu.Package?
function PackageManager:getPackage(name)
	return self.loader.packages[name]
end

---@return string?
function PackageManager:getPackageDir(name)
	return self.loader.dirs[name]
end

---@return string?
function PackageManager:getPackageRealPath(name)
	return self.loader.real_paths[name]
end

---@param _type string
---@return rizu.Package[]
function PackageManager:getPackagesByType(_type)
	return self.loader:getPackagesByType(_type)
end

return PackageManager
