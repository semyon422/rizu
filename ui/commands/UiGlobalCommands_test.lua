local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local Registry = require("rizu.command.Registry")
local PaletteState = require("rizu.command.PaletteState")
local UiGlobalCommands = require("ui.commands.UiGlobalCommands")
local Localization = require("ui.localization.Localization")

local test = {}

---@param t testing.T
function test.open_chart_from_palette(t)
	local ui = {api = FakeGameApi(), localization = Localization(), screen_manager = {input_screen = {}},
		chart_loading = {}, skin_editor = true} ---@type table
	function ui:setScreen(screen) self.next_screen = screen end
	local registry = Registry()
	registry:pushContext("ui_global", UiGlobalCommands(ui --[[@as ui.UserInterface]]))
	local palette = PaletteState(registry)
	palette:setQuery("open chart")
	local show = rawget(love.window, "showFileDialog")
	local choose ---@type fun(files: string[])
	rawset(love.window, "showFileDialog", function(_, callback, settings)
		t:eq(settings.filters["osu!"], "osu")
		t:eq(settings.filters["K-Shoot MANIA"], "ksh")
		choose = callback
	end)
	local ok, err = palette:confirmSelection()
	rawset(love.window, "showFileDialog", show)
	assert(ok, err)
	choose({})
	t:eq(ui.next_screen, nil)
	for _, path in ipairs({"/songs/test.ksh", "/songs/test.osu"}) do
		choose({path})
		t:eq(ui.next_screen, ui.chart_loading)
		t:eq(ui.skin_editor, false)
		t:tdeq(ui.play_options, {path = path})
	end
end

return test
