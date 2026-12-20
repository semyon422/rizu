local Preview = require("rizu.api.fake.Preview")
local UserInterface = require("ui.UserInterface")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

---@param t testing.T
function test.preview_runs_with_private_settings(t)
	local preview = Preview(UserInterface)
	preview:load()
	local ui = preview.ui --[[@as ui.UserInterface]]
	t:assert(FakeFilesystem * ui.config.fs)
	t:assert(ui.config:save())
	preview:receive({name = "update", time = 0, 0.01})
	t:eq(preview.api.media.time, 0.01)
	preview:receive({name = "draw", time = 0})
	preview:receive({name = "quit", time = 0})
end

return test
