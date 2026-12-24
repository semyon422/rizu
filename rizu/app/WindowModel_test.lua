local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")
local WindowModel = require("rizu.app.WindowModel")

local test = {}

---@param t testing.T
function test.set_resolution_updates_settings_and_window(t)
	local settings = Settings.createConfig(FakeFilesystem())
	local window_model = WindowModel(settings)
	local old_love = love
	local actual_width, actual_height, actual_flags
	_G.love = {
		window = {
			updateMode = function(width, height, flags)
				actual_width = width
				actual_height = height
				actual_flags = flags
			end,
		},
	}

	window_model:setResolution(1920, 1080)
	_G.love = old_love

	local keys = Settings.keys.graphics
	t:eq(settings:getNumber(keys.window_width), 1920)
	t:eq(settings:getNumber(keys.window_height), 1080)
	t:eq(actual_width, 1920)
	t:eq(actual_height, 1080)
	t:eq(actual_flags.fullscreen, false)
	t:eq(actual_flags.fullscreentype, "exclusive")
	t:eq(actual_flags.vsync, jit.os == "Windows" and 1 or 0)
end

---@param t testing.T
function test.f11_applies_desktop_dimensions_once(t)
	local settings = Settings.createConfig(FakeFilesystem())
	local window_model = WindowModel(settings)
	window_model.cursor_name = settings:getChoice(Settings.keys.graphics.cursor)
	local old_love = love
	local calls = 0
	local width, height = 0, 0
	_G.love = {
		window = {
			getDesktopDimensions = function() return 2560, 1440 end,
			setVSync = function() end,
			updateMode = function(w, h)
				calls = calls + 1
				width, height = w, h
			end,
		},
	}

	window_model:receive({name = "keypressed", "f11"})
	window_model:updateWindowState()
	_G.love = old_love

	t:eq(calls, 1)
	t:eq(width, 2560)
	t:eq(height, 1440)
end

return test
