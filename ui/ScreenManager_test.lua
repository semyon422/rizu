local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local UserInterface = require("ui.UserInterface")
local Sounds = require("ui.Sounds")

local test = {}

---@return ui.UserInterface
local function createUI()
	local game = {api = FakeGameApi()}
	local ui = UserInterface(game --[[@as rizu.game.GameController]], "")
	local viewport = ui.screen_manager.viewport
	viewport.gate.pending = false
	viewport.gate.built = {width = 2560, height = 1080, logical_width = 1280, logical_height = 540, dpi = 2}
	function viewport:load() end
	function viewport:update() end
	local loadSounds = Sounds.load
	Sounds.load = function() end
	local ok, err = pcall(ui.load, ui)
	Sounds.load = loadSounds
	assert(ok, err)
	return ui
end

---@param t testing.T
function test.every_destination_opens_and_returns(t)
	local ui = createUI()
	local manager = ui.screen_manager
	t:eq(#manager.screen_registry, 15)
	t:eq(manager.overlay, ui.overlay)
	t:eq(manager.input_screen, ui.main_menu)
	t:eq(#ui.main_menu.destinations, 13)
	for i, screen in ipairs(ui.main_menu.destinations) do
		ui.main_menu.selected = i
		manager:receive({name = "keypressed", time = 0, "return"})
		t:eq(manager.input_screen, screen)
		t:eq(#manager.visible_screens, 1)
		manager:receive({name = "keypressed", time = 1, "escape"})
		t:eq(manager.input_screen, ui.main_menu)
	end
	local screens = manager.screen_registry
	ui:unload()
	for _, screen in ipairs(screens) do t:eq(screen.loaded, false) end
end

---@param t testing.T
function test.centered_canvas_matches_high_dpi_pointer_input(t)
	local ui = createUI()
	local manager = ui.screen_manager
	for _, screen in ipairs(manager.screen_registry) do
		t:eq(screen.root.width, 1920)
		t:eq(screen.root.height, 1080)
		t:tdeq({screen.root:getWorldPosition()}, {160, 0})
	end
	local inputs = ui.inputs
	inputs:beginFrame(490, 75)
	manager:acceptInputs(inputs)
	local mods = {control = false, shift = false, alt = false, super = false}
	inputs:dispatch({name = "mousepressed", time = 0, 490, 75, 1}, mods)
	inputs:dispatch({name = "mousereleased", time = 1, 490, 75, 1}, mods)
	t:eq(manager.input_screen, ui.song_select)
	manager:resize({width = 1600, height = 1200, logical_width = 1600, logical_height = 1200, dpi = 1})
	t:tdeq({ui.overlay.root:getWorldPosition()}, {0, 150})
end

---@param t testing.T
function test.rebuild_to_small_portrait_window_preserves_menu_and_hit_targets(t)
	local ui = createUI()
	local manager = ui.screen_manager
	manager:resize({width = 1920, height = 1080, logical_width = 1920, logical_height = 1080, dpi = 1})
	manager:resize({width = 240, height = 360, logical_width = 240, logical_height = 360, dpi = 1})
	t:eq(manager.input_screen, ui.main_menu)
	t:eq(ui.main_menu.ui_scale, 0.125)
	ui.inputs:beginFrame(85, 135)
	manager:acceptInputs(ui.inputs)
	t:eq(ui.inputs.mouse_target, ui.main_menu.root.children[1])
end

---@param t testing.T
function test.overlay_exit_veto_and_outgoing_screens(t)
	local ui = createUI()
	local manager = ui.screen_manager
	function ui.overlay:receive() return true end
	manager:receive({name = "keypressed", time = 0, "return"})
	t:eq(manager.input_screen, ui.main_menu)
	local exit = ui.main_menu.exit
	function ui.main_menu:exit() return false end
	t:eq(ui:setScreen(ui.editor), false)
	ui.main_menu.exit = exit
	ui.main_menu.root:fadeOut(0.15)
	t:assert(ui:setScreen(ui.editor, true))
	manager:update(0.1)
	t:eq(#manager.visible_screens, 2)
	manager:update(0.1)
	t:eq(#manager.visible_screens, 1)
	t:eq(manager.visible_screens[1], ui.editor)
end

---@param t testing.T
function test.result_draws_above_next_screen_and_can_be_reentered(t)
	local ui = createUI()
	local manager = ui.screen_manager
	ui:setScreen(ui.result)
	ui:setScreen(ui.song_select, true)
	t:eq(manager.input_screen, ui.song_select)
	t:eq(manager.visible_screens[2], ui.result)
	ui:setScreen(ui.result)
	manager:update(0.1)
	t:eq(#manager.visible_screens, 1)
	t:eq(manager.visible_screens[1], ui.result)
end

return test
