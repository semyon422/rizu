local pkg = require("aqua.pkg")

-- A LÖVE thread (no arg) shares the require path with the main thread, which adds package folders to it.
if love and love.filesystem and not arg then
	pkg.import_love()
	pkg.export_lua()
	return
end

-- Common paths
pkg.addc()
pkg.addc("3rd-deps/lib")
pkg.addc("bin/lib")
pkg.addc("tree/lib/lua/5.1")

pkg.add() -- Root folder
pkg.add("3rd-deps/lua")
pkg.add("aqua")
if not love then pkg.add("pkg/rizu_mania") end
pkg.add("tree/share/lua/5.1")

local or_root = os.getenv("OR_ROOT")
if or_root then
	pkg.add(or_root .. "/lualib")
end

-- Platform specific binaries
if jit then
	if jit.os == "Windows" then
		pkg.addc("bin/win64")
	elseif jit.os == "Linux" then
		pkg.addc("bin/linux64")
	elseif jit.os == "OSX" then
		pkg.addc("bin/mac64")
		pkg.addc("../Frameworks")
	end
end

pkg.export_lua()
if love and love.filesystem then
	pkg.export_love()
end
