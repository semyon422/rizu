local FakeFilesystem = require("fs.FakeFilesystem")
local PackageLoader = require("rizu.pkg.PackageLoader")

local test = {}

---@param t testing.T
function test.only_loads_mounted_packages(t)
	local fs = FakeFilesystem()
	local loader = PackageLoader()
	loader:load(fs, {})
	t:eq(#loader:getPackages(), 0)

	for path, data in pairs({
		["pkg/example"] = '{"name":"example"}',
		["mounted/copy"] = '{"name":"example"}',
		["mounted/good"] = '{"name":"another"}',
		["mounted/bad"] = '{"name":"bad", 5: 1}',
	}) do
		fs:createDirectory(path)
		fs:write(path .. "/pkg.json", data)
	end
	loader:load(fs, {"mounted/good", "mounted/copy", "mounted/bad"})
	local packages = loader:getPackages()
	t:eq(#packages, 2)
	t:eq(packages[1].name, "another")
	t:eq(loader.dirs.example, "mounted/copy")
	t:eq(packages[2].name, "example")
	t:assert(not loader.packages.bad)
end

return test
