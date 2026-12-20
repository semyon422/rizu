local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local Localization = require("ui.localization.Localization")
local LocalResult = require("ui.screens.result_v2.LocalResult")
local Resources = require("ui.Resources")

local test = {}

---@param t testing.T
function test.finished_play_and_standalone_replay(t)
	if not love.graphics.isActive() then assert(love.window.setMode(1280, 720)) end
	Resources.load()
	local api = FakeGameApi()
	api.result.getResult = function()
		return {mode = "taiko", hits = 1234, misses = 2, pause_count = 0}
	end
	local ui = {api = api, localization = Localization(), play_options = {path = "/song.osu"}, chart_loading = {}}
	function ui:setScreen(screen) self.next_screen = screen end
	local screen = LocalResult(ui --[[@as any]])
	screen:load()
	screen:resize(1280, 720)
	screen:enter()
	screen:flush()
	t:eq(screen.mode.text, "TAIKO")
	t:eq(screen.hits.text, "1234")
	t:eq(screen.misses.text, "2")
	screen:receive({name = "keypressed", "r"})
	t:eq(ui.next_screen, ui.chart_loading)
	t:tdeq(ui.play_options, {path = "/song.osu", replay = true})
	screen:start(false)
	t:tdeq(ui.play_options, {path = "/song.osu", replay = false})
	screen:unload()
end

return test
