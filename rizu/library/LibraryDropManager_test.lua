local FakeFilesystem = require("fs.FakeFilesystem")
local fs_util = require("fs_util")
local LibraryDropManager = require("rizu.library.LibraryDropManager")
local Notifications = require("rizu.notifications.Notifications")
local Settings = require("rizu.config.Settings")
local SkinRegistry = require("rizu.skin.SkinRegistry")

local test = {}

---@param t testing.T
function test.osk_import_reports_extraction_and_registration_results(t)
	local fs = FakeFilesystem()
	local registry = SkinRegistry(fs, Settings.createConfig(fs))
	local notifications = Notifications()
	local manager = LibraryDropManager({}, registry, notifications)
	local extract = fs_util.extractAsync
	local function fake_extract(path, directory)
		if path == "broken.osk" then return nil, "bad archive" end
		fs:createDirectory(directory)
		if path == "valid.osk" then fs:write(directory .. "/skin.ini", "[General]\nName: Arrows") end
		return true
	end
	fs_util.extractAsync = fake_extract
	local ok, err = pcall(function()
		for _, path in ipairs({"broken.osk", "empty.osk", "valid.osk"}) do
			manager:receive({name = "filedropped", {
				getFilename = function() return path end,
				open = function() end,
				read = function() return "" end,
			}})
		end
	end)
	fs_util.extractAsync = extract
	assert(ok, err)
	local list = notifications.notifications
	t:eq(#list, 3)
	t:eq(list[1].kind, "success")
	t:eq(list[1].text, "Arrows")
	t:eq(list[2].kind, "error")
	t:eq(list[3].kind, "error")
	t:eq(list[3].text, "broken: bad archive")
end

return test
