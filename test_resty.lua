require("pkg_config")

local pkg = require("aqua.pkg")

local pprint = require("pprint")
pprint.export()

-- lua-nginx-module bug fix
coroutine.wrap = require("icc.co").wrap

local luacov_runner
local ok, err = pcall(require, "luacov.runner")
if ok then
	luacov_runner = err
	luacov_runner.init()
end

pkg.export_lua()

local Testing = require("testing.Testing")
local BaseTestingIO = require("testing.BaseTestingIO")

local tio = BaseTestingIO()
tio.blacklist = {
	".git",
	".kilo",
	"3rd-deps",
	"tree",
	"tmp/",
	"userdata",
	"build/deps",
	"releases",
	"current",
	"previous",
}

require("testing.FakeLove").install()
local loader = require("rizu.pkg.PackageLoader")()
loader:load(require("fs.LinuxFilesystem")(), {})
loader:addLua()
require("rizu.pkg.PackageRequire")():require(loader)

local testing = Testing(tio)

-- Parse flags: --json enables structured JSON output
local i = 1
local json_mode = false
while i <= #arg do
	if arg[i] == "--json" then
		json_mode = true
		table.remove(arg, i)
	else
		i = i + 1
	end
end

local file_pattern, method_pattern = arg[1], arg[2]
if json_mode then
	testing:test_json(file_pattern, method_pattern)
else
	testing:test(file_pattern, method_pattern)
end

if luacov_runner then
	debug.sethook(nil)
	luacov_runner.save_stats()
	require("luacov.reporter.lcov").report()
end

os.exit()
