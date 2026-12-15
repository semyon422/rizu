if arg[2] == "cli" then
	table.remove(arg, 1)
	table.remove(arg, 1)
	dofile("sea/app/cli.lua")
	return
end

require("mime")
require("ltn12")
require("enet")
require("socket")

if arg[2] == "debug" then
	require("lldebugger").start()
end

require("pkg_config")

require("pprint").export()
require("coext").export()

---@type {init: fun(), save_stats: fun()}?
local luacov_runner
if arg[2] == "test" then
	local ok, runner = pcall(require, "luacov.runner")
	if ok then
		runner.init()
		luacov_runner = runner
	end
end

local deco = require("deco")
deco.read_file = love.filesystem.read
deco.blacklist = {
	"3rd-deps",
	"tree",
	"aqua/byte.lua",
}

local reqprof = require("reqprof")
if love.filesystem.getInfo("reqprof", "file") then
	deco.add(reqprof.ProfileDecorator())
	print("enabled reqprof.ProfileDecorator")
end

local typecheck = require("typecheck")
if love.filesystem.getInfo("typecheck", "file") then
	typecheck.strict = true
	deco.add(require("typecheck.TypeDecorator")())
	deco.add(require("typecheck.ClassDecorator")())
	print("enabled typecheck.TypeDecorator")
	print("enabled typecheck.ClassDecorator")
end

deco.replace_loader()

local ffi = require("ffi")

local source = love.filesystem.getSource()
local root = source:match("%.love$") and love.filesystem.getSourceBaseDirectory() or source

if jit.os == "Windows" then
	local winapi = require("winapi")
	winapi.putenv("PATH", ("%s;%s"):format(winapi.getenv("PATH"), root .. "/bin/win64"))
	winapi.chdir(root)
elseif jit.os == "Linux" then
	local ldlp = os.getenv("LD_LIBRARY_PATH")
	if not ldlp or not ldlp:find("bin/linux64") then
		ffi.cdef("int setenv(const char *name, const char *value, int overwrite);")
		ffi.C.setenv("LD_LIBRARY_PATH", (ldlp or "") .. ":" .. root .. "/bin/linux64", true)
		os.execute(("%q %q &"):format(arg[-2], arg[1]))
		return os.exit()
	end
	ffi.cdef("int chdir(const char *path);")
	ffi.C.chdir(root)
elseif jit.os == "OSX" then
	local ldlp = os.getenv("DYLD_FALLBACK_LIBRARY_PATH")
	if not ldlp or not ldlp:find("bin/mac64") then
		ffi.cdef("int setenv(const char *name, const char *value, int overwrite);")
		ffi.C.setenv("DYLD_FALLBACK_LIBRARY_PATH", root .. "/bin/mac64", true)
	end
	ffi.cdef("int chdir(const char *path);")
	ffi.C.chdir(root)
end

love.errorhandler = require("errhand")

love.filesystem.unmountCommonPath("appsavedir")
love.filesystem.unmountFullPath(root)
assert(love.filesystem.mountFullPath(root, "/", "readwrite", false))

require("log_print").install("userdata/log.txt", true)

setmetatable(_G, {__newindex = function(a, b, c)
	print("__newindex", a, b, c, debug.traceback())
	rawset(a, b, c)
end})

if arg[2] == "test" then
	require("test_love")(luacov_runner)
	return
end

-- LÖVE drives the updater until the game is ready to take over.
local current_loop = love.run()
function love.run()
	return function()
		return current_loop()
	end
end

local delay = require("delay")
delay.set_timer(love.timer.getTime)

---@param game rizu.game.GameController|rizu.api.fake.Preview
local function startLoop(game)
	local loop = require("rizu.loop.Loop")
	loop:init()
	current_loop = loop:run()
	loop:add(game)
end

if arg[2] == "ui" then
	local preview = require("rizu.api.fake.Preview")(require(arg[3] or "ui.UserInterface"))
	preview:load()
	startLoop(preview)
	return
end

---@type rizu.game.GameController?
local game

local thread = require("thread")
thread.setInitFunc(function(packageLoader)
	if not packageLoader then
		return
	end
	local PackageLoader = require("rizu.pkg.PackageLoader")
	local PackageRequire = require("rizu.pkg.PackageRequire")
	setmetatable(packageLoader, PackageLoader)
	---@cast packageLoader rizu.PackageLoader
	local packageRequire = PackageRequire()
	local pkgs = packageLoader:getPackagesByType("require")
	packageRequire:require(pkgs)
end, function()
	return {game and game.packageManager.loader}
end)

thread.coro(function()
	local UpdateController = require("rizu.update.UpdateController")
	local updateController = UpdateController()
	local needRestart = updateController:updateAsync()
	if needRestart then
		thread.unload()
		thread.waitAsync()
		return love.event.quit("restart")
	end
	if not updateController.updater.skipped then
		thread.stopThreads()
	end

	love.update = nil
	local GameController = require("rizu.game.GameController")
	game = GameController(updateController.network)

	game:load()

	-- Keep pending DNS and filesystem callbacks alive while loading game packages on startup workers.
	if updateController.updater.skipped then
		local pool = thread.ThreadPool
		for _, worker in pairs(pool.threads) do
			worker:init(pool.initFunc, pool.initArgsFunc())
		end
	end

	startLoop(game)

	if updateController.updater.skipped then
		delay.wait(function() return updateController.finished end)
	end
	if updateController.ready and updateController.updater.skipped then
		game.api.notifications:post("success", "update_ready", "Update downloaded", "Restart Rizu to install the update.")
	elseif updateController.failed then
		game.api.notifications:post("error", "update_failed", "Update failed", updateController.updater.status)
	end
end)()
