return function(luacov_runner)
	local loader = require("rizu.pkg.PackageLoader")()
	loader:load(require("fs.LoveFilesystem")(), {})
	loader:addLua()
	require("rizu.pkg.PackageRequire")():require(loader)
	local stbl = require("stbl")
	local utf8validate = require("utf8validate")
	local typecheck = require("typecheck")

	function love.errorhandler(msg)
		if type(msg) ~= "string" then
			if type(msg) ~= "table" then
				msg = tostring(msg)
			else
				local ok, encoded = pcall(stbl.encode, msg)
				msg = ok and encoded or tostring(msg)
			end
		end
		print(typecheck.fix_traceback(utf8validate(msg)) .. "\n" .. typecheck.fix_traceback(debug.traceback()))
		os.exit(1)
		return function() end
	end

	local Testing = require("testing.Testing")
	local BaseTestingIO = require("testing.BaseTestingIO")

	local tio = BaseTestingIO()
	tio.blacklist = {
		".git",
		"3rd-deps",
		"tree",
		"userdata",
		"storages",
		"build/deps/",
	}

	local testing = Testing(tio)
	testing.file_pattern = "_lovetest%.lua$"

	local file_pattern, method_pattern = arg[3], arg[4]
	testing:test(file_pattern, method_pattern)

	if luacov_runner then
		debug.sethook(nil)
		luacov_runner.save_stats()
		require("luacov.reporter.lcov").report()
	end

	os.exit(testing.fail == 0 and 0 or 1)
end
