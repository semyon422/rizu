local MainMenuV2 = require("ui.screens.main_menu_v2.MainMenuV2")
local PlayButton = require("ui.screens.main_menu_v2.PlayButton")
local MenuButton = require("ui.screens.main_menu_v2.MenuButton")
local Localization = require("ui.localization.Localization")
local Resources = require("ui.Resources")
local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local PopupContainer = require("ui.views.PopupContainer")
local BackgroundLayers = require("ui.screens.main_menu_v2.BackgroundLayers")
local LayerRow = require("ui.screens.main_menu_v2.LayerRow")
local FakeFilesystem = require("fs.FakeFilesystem")
local UiConfig = require("ui.UiConfig")
local Colors = require("ui.Colors")
local LocalProfile = require("ui.screens.main_menu_v2.LocalProfile")
local UiActions = require("ui.UiActions")

local test = {}

---@param online {[string]: function}? Overrides for the fake online api
---@return ui.screens.main_menu_v2.MainMenuV2
local function newScreen(online)
	local api = FakeGameApi()
	api.scores.session_start = os.time() - 3725
	for k, v in pairs(online or {}) do api.online[k] = v end
	local popup_container = PopupContainer()
	local ui = {localization = Localization(), api = api, overlay = {popup_container = popup_container},
		config = UiConfig(FakeFilesystem(), "ui.json")}
	local screen = MainMenuV2(ui --[[@as ui.UserInterface]]) ---@diagnostic disable-line: missing-fields
	screen.root:add(popup_container) -- the overlay's, over the screen
	screen:load()
	screen:resize(1600, 900)
	screen:enter() -- as setScreen() does
	return screen
end

local function setup()
	if not love.graphics.isActive() then assert(love.window.setMode(1600, 900)) end
	Resources.load()
end

---@param t testing.T
function test.enter_animates_again_after_an_exit_that_never_stepped(t)
	setup()
	local screen = newScreen()
	screen:enter()
	screen.root:finishTransforms()

	-- Hidden at once, as the welcome transition does: exit() starts but is never stepped.
	screen:exit()
	screen:enter()

	t:eq(screen.background.scale_x, 1.18)
	t:eq(screen.root.opacity, 0)
	screen.root:finishTransforms()
	screen.background:finishTransforms()
	t:eq(screen.background.scale_x, 1)
	t:eq(screen.background.rotation, 0)
	t:eq(screen.root.opacity, 1)
end

---@param t testing.T
function test.top_bar_stays_at_the_right_edge_when_the_clock_changes_width(t)
	setup()
	local screen = newScreen()
	screen.clock:setText("88:88:88:88")
	screen.top_bar:fitContent()
	screen:update(0)
	screen:flush()
	local bar, content = screen.top_bar, screen.content

	t:eq(screen.clock.text, os.date("%H:%M"))
	t:eq(bar.x + bar.width, content.width - 40)
	local quit = bar.children[#bar.children]
	t:eq(quit.x + quit.width, bar.width)
end

---@param t testing.T
function test.icon_copy_pulses_with_the_beat(t)
	setup()
	local beat = 3.25 ---@type number?
	local button = PlayButton("PLAY", function() end, function() return beat end)
	button:update(0)
	t:eq(button.pulse.scale_x, 1.1)
	t:eq(button.pulse.opacity, 0.75)

	beat = nil
	button:update(0.5) -- no beat and no bpm: one pulse a second
	t:eq(button.pulse_phase, 0.75)
end

---@param t testing.T
function test.player_card_shows_the_name_and_local_ratings(t)
	setup()
	local screen = newScreen()
	local card = screen.player_card
	t:eq(card.name.text, "Player")
	t:eq(card.rating.text, "1235.20")
	t:eq(card.pp.text, "4321")
	t:eq(card.rating_column.children[2].text, "LOCAL RATING") ---@diagnostic disable-line: undefined-field
	t:eq(card.pp_column.children[2].text, "LOCAL PP") ---@diagnostic disable-line: undefined-field
	-- Refitted to the new ratings, so the card hugs its content.
	t:eq(card.width, card.pp_column.x + card.pp_column.width)
	screen:update(0)
	screen:draw()
end

---@param t testing.T
function test.player_card_offers_login_until_logged_in(t)
	setup()
	local logged_in = false
	local listeners = {} ---@type fun()[]
	local function on_account_changed() for _, f in ipairs(listeners) do f() end end
	local screen = newScreen({
		isLoggedIn = function() return logged_in end,
		getUsername = function() return logged_in and "nimue" or nil end,
		on = function(_, event, f)
			if event == "account_changed" then listeners[#listeners + 1] = f end
			return function() end
		end,
	})
	local card = screen.player_card
	t:eq(card.children[1], card.account)
	t:assert(not card.profile.parent, "profile hidden")
	t:eq(card.rating.text, "1235.20")
	t:eq(card.pp.text, "4321")

	logged_in = true
	on_account_changed()
	t:eq(card.children[1], card.profile)
	t:assert(not card.account.parent, "buttons hidden")
	t:eq(card.name.text, "nimue")
	t:eq(card.width, card.pp_column.x + card.pp_column.width)
end

---@param t testing.T
function test.click_releases_the_press_without_a_mouse_up(t)
	setup()
	local button = PlayButton("PLAY", function() end)
	button:onMouseDown({button = 1} --[[@as gui.MouseDownEvent]]) ---@diagnostic disable-line: missing-fields
	button:finishTransforms()
	t:eq(button.scale_x, 0.975)

	button:onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	button:finishTransforms()

	t:eq(button.scale_x, 1)
end

---@param t testing.T
function test.long_labels_shrink_then_truncate(t)
	setup()
	local short_font, short = MenuButton.fit("Editor", 110)
	t:eq(short, "Editor")
	t:eq(short_font, Resources.getFont("bold", 19))

	local long = "Configuración avanzada"
	local font, text = MenuButton.fit(long, 110)
	t:assert(font:getWidth(text) <= 110, "fits")
	t:assert(text ~= long and text:sub(-3) == "…", "truncated")
	t:eq(font, Resources.getFont("bold", 14))
end

---@param t testing.T
function test.session_panel_and_buttons_stack_above_play(t)
	setup()
	local screen = newScreen()
	screen:update(0)
	screen:flush()
	local play, buttons, panel = screen.play_button, screen.buttons, screen.session_panel
	t:eq(buttons.y + buttons.height, play.y - 20)
	t:eq(panel.y + panel.height, buttons.y - 16)
	t:eq(buttons.x + buttons.width, play.x + play.width)
	t:eq(#buttons.children, 5)

	t:eq(panel.stats.firsts, 2)
	local time = os.time
	os.time = function() return screen.ui.api.scores:getSessionStart() + 3725 end ---@diagnostic disable-line: duplicate-set-field
	local ok, err = pcall(panel.update, panel, 0)
	os.time = time
	assert(ok, err)
	t:eq(panel.time_text, "1:02:05")
	screen:draw()
end

---@param t testing.T
function test.status_line_spans_the_bottom_under_the_music_strip_and_play(t)
	setup()
	local screen = newScreen()
	screen:update(0)
	screen:flush()
	local strip, line, play, content = screen.music_strip, screen.status_line, screen.play_button, screen.content
	t:eq(line.x, 0)
	t:eq(line.width, content.width)
	t:eq(line.y + line.height, content.height)
	t:eq(strip.x, 40)
	t:eq(strip.y + strip.height, line.y - 20)
	t:eq(play.y + play.height, line.y - 20)
	screen.root:finishTransforms() -- past the fade-in, which starts at opacity 0
	screen:draw()
end

---@param t testing.T
function test.music_strip_follows_the_selection_and_the_pause(t)
	setup()
	local screen = newScreen()
	local strip, api = screen.music_strip, screen.ui.api
	screen:flush()
	local next_button, pause, previous = strip.children[2], strip.children[3], strip.children[4]
	t:eq(next_button.x + next_button.width, strip.width - 8)
	t:eq(pause.x + pause.width, next_button.x)
	t:eq(previous.x + previous.width, pause.x)
	t:eq(strip.buttons_x, previous.x)
	local chart = assert(api.charts:getSelectedChart())
	t:eq(strip.title, chart.title)
	t:eq(strip.artist, chart.artist)
	t:eq(strip.pause_button.icon, Resources.sprites.icon_pause)

	api.media:togglePreview()
	strip:update(0)
	t:eq(strip.pause_button.icon, Resources.sprites.icon_play)

	strip:bind({title = ("very long title "):rep(20), artist = ""} --[[@as rizu.api.Chart]]) ---@diagnostic disable-line: missing-fields
	t:assert(strip.title:sub(-3) == "…", "a long title is cut before the buttons")
	t:eq(strip.artist, screen.ui.localization:get("music_player.unknown_artist"))
	strip:bind(nil)
	t:eq(strip.title, screen.ui.localization:get("music_player.no_song"))
	screen:draw()
end

---@param t testing.T
function test.status_line_scrolls_recent_scores(t)
	setup()
	local scores = {{player_name = "aqua", title = "Song", difficulty = "4K Hard", accuracy = 0.9784}}
	local listeners = {} ---@type {[string]: fun()}
	local screen = newScreen({
		getRecentScores = function() return scores end,
		on = function(_, event, f)
			listeners[event] = f
			return function() end
		end,
	})
	local line = screen.status_line
	t:eq(#line.items, 1)
	t:eq(line.items[1].parts[1].text, "aqua")
	t:eq(line.items[1].parts[2].text, "97.84%")
	t:eq(line.items[1].parts[3].text, "Song [4K Hard]")
	line:update(1)
	t:eq(line.offset, -60)
	screen.root:finishTransforms()
	screen:draw()

	scores = {{player_name = "ren", title = "Untitled", difficulty = "", accuracy = 1}}
	listeners.recent_scores_changed()
	t:eq(line.items[1].parts[3].text, "Untitled", "no brackets without a difficulty name")

	scores = {}
	listeners.recent_scores_changed()
	t:eq(#line.items, 0)
	line:update(1)
	screen:draw()
end

---@param t testing.T
function test.players_coming_online_pass_by_once_after_what_is_on_screen(t)
	setup()
	local scores = {} ---@type rizu.api.Online.RecentScore[]
	for i = 1, 10 do
		scores[i] = {player_name = "p" .. i, title = "A song with a fairly long title " .. i, difficulty = "4K", accuracy = 0.95}
	end
	local listeners = {} ---@type {[string]: function[]}
	local function emit(event, ...) for _, f in ipairs(listeners[event] or {}) do f(...) end end
	local screen = newScreen({
		getRecentScores = function() return scores end,
		on = function(_, event, f)
			listeners[event] = listeners[event] or {}
			table.insert(listeners[event], f)
			return function() end
		end,
	})
	screen:update(0)
	screen:flush()
	local line = screen.status_line
	local x = line:getItemsX()
	local visible = 0
	while x < line.width do
		visible = visible + 1
		x = x + line.items[visible].width + 32
	end

	emit("player_joined", {name = "kaede", avatar_url = "k.png", chartplays_count = 0, play_time = 0})
	local join = line.items[visible + 1]
	t:assert(join.once, "goes right after the items on screen")
	t:eq(join.parts[2].text, "kaede")
	t:eq(join.parts[3].text, "is online")
	emit("recent_scores_changed")
	t:eq(#line.items, 11, "new scores keep it")

	for _ = 1, 200 do line:update(1) end
	t:eq(#line.items, 10, "gone once it has passed")
	t:assert(line.offset <= 0)
	screen:draw()
end

---@param t testing.T
function test.presence_shows_the_latest_players_and_lists_everyone(t)
	setup()
	local listeners = {} ---@type {[string]: function[]}
	local function emit(event, ...) for _, f in ipairs(listeners[event] or {}) do f(...) end end
	local screen = newScreen({
		on = function(_, event, f)
			listeners[event] = listeners[event] or {}
			table.insert(listeners[event], f)
			return function() end
		end,
	})
	screen:update(0)
	screen:flush()
	local presence, bar, clock, content = screen.presence, screen.top_bar, screen.clock, screen.content
	t:eq(presence.text, "42 online")
	t:eq(#presence.players, 42)
	t:assert(presence.x + presence.width < clock.x, "left of the clock")
	t:eq(bar.x + bar.width, content.width - 40)
	screen.root:finishTransforms()
	screen:draw()

	emit("player_joined", {name = "kaede", chartplays_count = 0, play_time = 0})
	t:eq(presence.joined, 0, "the newest avatar grows in")
	presence:update(1)
	t:eq(presence.joined, 0.4)

	screen.ui.api.online.getOnlineCount = function() return 1234 end
	emit("online_count_changed")
	screen:flush()
	t:eq(presence.text, "1234 online")
	t:eq(bar.x + bar.width, content.width - 40, "the bar refits to the wider count")

	t:assert(presence:open())
	local list = assert(presence.popup)
	screen:flush()
	t:eq(screen.ui.overlay.popup_container.popup, list)
	t:eq(list.list:getRowCount(), 42)
	t:eq(list.height, 520, "a long list scrolls")
	screen:draw()
	t:assert(presence:close())
	t:eq(screen.ui.overlay.popup_container.popup, nil)

	presence:open()
	screen.ui.overlay.popup_container:onMouseDown()
	t:eq(presence.popup, nil, "a click outside closes it")
end

---@param t testing.T
function test.entering_again_counts_plays_made_since(t)
	setup()
	local screen = newScreen()
	local scores = screen.ui.api.scores
	scores.getSessionStats = function(_, f) f({plays = 3, firsts = 2}) end
	scores.getTotalRatings = function(_, f) f({pp = 700, rizu = 4900}) end

	-- Off to song select and gameplay, then back: the screen is not loaded again.
	screen:exit()
	screen:enter()

	t:eq(screen.session_panel.stats.plays, 3)
	t:eq(screen.player_card.rating.text, "4900.00")
	t:eq(screen.player_card.pp.text, "700")
end

---@param t testing.T
function test.a_picked_image_becomes_a_parallax_layer(t)
	setup()
	local directory = BackgroundLayers.directory
	BackgroundLayers.directory = "test_main_menu_background"
	local screen = newScreen()
	local layers, panel = screen.background_layers, screen.background_panel
	love.filesystem.write("test_bg_source.png", love.image.newImageData(4, 2):encode("png"):getString())
	love.filesystem.write("test_bg_source.txt", "not an image")
	local save = love.filesystem.getRealDirectory("test_bg_source.png") -- an absolute path, as the dialog gives
	t:eq(#screen.background.layers, 3, "the default art")
	t:eq(screen.background.layers[3].image, Resources.images.main_menu_petals)

	-- The panel picks the front layer through the file dialog.
	panel.file_picker = {open = function(_, _, _, callback) callback(save .. "/test_bg_source.png") end} ---@diagnostic disable-line: assign-type-mismatch
	panel:open()
	panel:pick("front") ---@diagnostic disable-line: invisible
	local path = "test_main_menu_background/front/test_bg_source.png"
	t:eq(layers:getPath("front"), path)
	t:assert(love.filesystem.getInfo(path), "copied into the save directory")
	t:eq(#screen.background.layers, 3)
	t:eq(screen.background.layers[3].image:getWidth(), 4)
	screen:update(0)
	local front_row ---@type ui.screens.main_menu_v2.LayerRow?
	for _, row in ipairs(panel.form.rows.children) do
		---@cast row ui.screens.main_menu_v2.LayerRow
		if LayerRow * row and row.file_name == "test_bg_source.png" then front_row = row end
	end
	t:assert(front_row and #front_row.buttons == 3, "a picked layer can go back to the default or be removed")
	screen:flush()
	screen:draw()
	love.graphics.present()

	local ok, err = layers:import("front", save .. "/test_bg_source.txt")
	t:assert(not ok and err, "a file that is not an image is refused")
	t:eq(layers:getPath("front"), path, "and keeps the working image")

	layers:remove("front")
	t:assert(not love.filesystem.getInfo(path), "the copy is deleted")
	t:eq(#screen.background.layers, 2, "an empty layer is not drawn")
	layers:reset("front")
	t:eq(screen.background.layers[3].image, Resources.images.main_menu_petals)

	panel:close()
	t:eq(panel.is_open, false)
	love.filesystem.remove("test_bg_source.png")
	love.filesystem.remove("test_bg_source.txt")
	love.filesystem.remove("test_main_menu_background/front")
	love.filesystem.remove("test_main_menu_background")
	BackgroundLayers.directory = directory
end

---@param t testing.T
function test.chat_shows_five_messages_until_focused(t)
	setup()
	local messages = {} ---@type sea.chat.ChatMessage[]
	for i = 1, 8 do
		messages[i] = {user_id = i, user_name = "player" .. i, text = "message " .. i, time = 0}
	end
	messages[7].role = "donator"
	messages[8].role = "admin"
	messages[6].text = ("a long message that wraps "):rep(6)
	local screen = newScreen({getChatMessages = function() return messages end})
	screen.root:finishTransforms()
	screen:update(0)
	screen:flush()
	local chat = screen.chat_box

	t:eq(chat.width, 520, "as wide as the music strip")
	local lines = chat:layoutLines()
	t:eq(#lines, 5)
	t:eq(lines[1].text[2], "Admin player8: ")
	t:eq(lines[2].text[2], "Supporter player7: ")
	t:eq(lines[2].text[1], Colors.yellow)
	t:assert(lines[2].y - lines[3].y > lines[1].y - lines[2].y, "the long message wraps")
	screen:draw()
	love.graphics.present()

	chat.input.focused = true
	t:eq(#chat:layoutLines(), 8)
	screen:draw()
	love.graphics.present()
end

---@param t testing.T
function test.chat_input_is_off_while_offline_or_logged_out(t)
	setup()
	local connected, logged_in = false, false
	local listeners = {} ---@type function[]
	local function on_account() for _, f in ipairs(listeners) do f() end end
	local screen = newScreen({
		isConnected = function() return connected end,
		isLoggedIn = function() return logged_in end,
		on = function(_, event, f)
			if event == "account_changed" then table.insert(listeners, f) end
			return function() end
		end,
	})
	local input = screen.chat_box.input
	t:eq(input.enabled, false)
	t:eq(input.placeholder, "Offline")

	connected = true
	on_account()
	t:eq(input.enabled, false)
	t:eq(input.placeholder, "Log in to chat")

	logged_in = true
	on_account()
	t:eq(input.enabled, true)
	t:eq(input.placeholder, "Message")
end

---@param action string
---@return gui.Inputs
local function inputs_for(action)
	---@diagnostic disable-next-line: missing-fields
	return {
		consumeActionJustPressed = function(_, pressed) return pressed == action end,
	} --[[@as gui.Inputs]]
end

---@param t testing.T
function test.player_card_opens_the_local_profile(t)
	setup()
	local screen = newScreen()
	screen:update(0)
	screen:flush()
	local profile = screen.profile_view
	t:eq(screen.showing_profile, false)
	t:assert(screen.menu_view.visible and screen.menu_view.enabled, "menu shown")
	t:assert(not profile.visible and not profile.enabled, "profile hidden")

	screen.player_card:onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	screen:update(0)
	screen:flush()

	t:eq(screen.showing_profile, true)
	t:assert(not screen.menu_view.visible and not screen.menu_view.enabled, "menu hidden")
	t:assert(profile.visible and profile.enabled, "profile shown")
	t:eq(profile.mode, "4key")
	t:eq(profile.subtitle_prefix.text, "4K")
	t:eq(profile.subtitle_suffix.text, "• Local")
	t:eq(profile.name_label.text, "Player")
	t:eq(profile.rating_label.text, "RATING (4K)")
	t:eq(profile.rating_value.text, "32.87")
	t:eq(profile.accuracy_value.text, "96.84%")
	t:eq(profile.time_value.text, "148.4h")
	t:eq(profile.count_value.text, "4,120")
	t:eq(profile.skill_values.speed.text, "34.82")
	t:eq(profile.skill_values.stamina.text, "31.40")
	t:eq(profile.skill_values.jacks.text, "29.15")
	t:eq(profile.skill_values.technical.text, "36.10")

	local fractions = LocalProfile.radarFractions(profile.data)
	t:eq(fractions[1], 0.9684)
	t:eq(fractions[2], 34.82 / 45)
	t:eq(fractions[3], 31.40 / 45)
	t:eq(fractions[4], 29.15 / 45)
	t:eq(fractions[5], 36.10 / 45)
	t:eq(LocalProfile.formatMode("14key2scratch"), "14K2S")
	t:eq(LocalProfile.formatPlayTime(180), "3m")
	t:eq(LocalProfile.formatCount(1000000), "1,000,000")

	-- Picking another keymode asks for its numbers and moves the selection.
	local scratch = profile.list_buttons[5]
	t:eq(scratch.text, "7K1S")
	t:eq(scratch.value, "7key1scratch")
	scratch:onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	t:eq(profile.mode, "7key1scratch")
	t:eq(profile.source, "local")
	t:eq(profile.rating_label.text, "RATING (7K1S)")
	t:assert(scratch.selected, "picked mode selected")
	t:assert(not profile.list_buttons[1].selected, "previous mode deselected")
	screen.root:finishTransforms()
	screen:draw()
	love.graphics.present()

	-- Radar and skill values are centered as one group, sharing their Y center.
	screen:update(0)
	screen:flush()
	local group = profile.lower_group
	local left = group.x + profile.radar.x
	local right = group.x + profile.skills_row.x + profile.skills_row.width
	t:assert(math.abs((left + right) / 2 - group.parent.width / 2) <= 1, "lower group centered in its area")
	local radar_center = profile.radar.y + profile.radar.height / 2
	local skills_center = profile.skills_row.y + profile.skills_row.height / 2
	t:assert(math.abs(radar_center - skills_center) <= 1, "radar and skills aligned by Y")

	-- Accept does not start a play from the profile, cancel goes back to the menu.
	screen:onHandleInputs(inputs_for(UiActions.accept))
	t:eq(screen.showing_profile, true)
	screen:onHandleInputs(inputs_for(UiActions.cancel))
	t:eq(screen.showing_profile, false)
	t:assert(screen.menu_view.visible and screen.menu_view.enabled, "menu back")
	t:assert(not profile.visible and not profile.enabled, "profile hidden again")

	-- Clicking the profile header goes back too.
	screen.player_card:onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	profile:finishTransforms()
	screen:update(0)
	screen:flush()
	local x, y = profile:getWorldBounds()
	profile:onMouseClick({button = 1, x = x + 10, y = y + 10} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	t:eq(screen.showing_profile, false)

	-- Leaving and re-entering the screen resets to the menu content.
	screen:setShowingProfile(true)
	screen:exit()
	screen:enter()
	t:eq(screen.showing_profile, false)
	t:assert(screen.menu_view.visible, "menu after re-enter")
	t:assert(not profile.visible, "profile hidden after re-enter")
	screen.root:finishTransforms()
	screen:draw()
	love.graphics.present()
end

---@param t testing.T
function test.local_profile_shows_online_leaderboards(t)
	setup()
	local screen = newScreen()
	local profile = screen.profile_view
	screen:setShowingProfile(true)

	local function source_button(source)
		for _, button in ipairs(profile.source_buttons) do
			if button.value == source then return button end
		end
		error("no source button " .. source)
	end

	t:eq(profile.source, "local")
	t:eq(#profile.list_buttons, 11, "local list is the keymodes")
	t:assert(source_button("local").selected, "local selected")

	source_button("online"):onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	screen:update(0)
	screen:flush()
	t:eq(profile.source, "online")
	t:assert(source_button("online").selected, "online selected")
	t:eq(#profile.list_buttons, 2, "online list is the leaderboards")
	t:eq(profile.list_buttons[1].text, "4K")
	t:eq(profile.leaderboard_id, 1)
	t:assert(profile.list_buttons[1].selected, "first leaderboard selected")
	t:eq(profile.subtitle_prefix.text, "Rank #42")
	t:eq(profile.subtitle_suffix.text, "• Global")
	t:eq(profile.rating_label.text, "RATING")
	t:eq(profile.rating_value.text, "31.70")
	t:eq(profile.accuracy_value.text, "96.50%")
	t:eq(profile.time_value.text, "30.0h")
	t:eq(profile.count_value.text, "900")
	t:eq(profile.skill_values.speed.text, "33.00")
	t:eq(profile.skill_values.stamina.text, "30.00")
	t:eq(profile.skill_values.jacks.text, "29.00")
	t:eq(profile.skill_values.technical.text, "35.00")
	screen:draw()
	love.graphics.present()

	-- A leaderboard without an entry shows dashes.
	profile.list_buttons[2]:onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	t:eq(profile.leaderboard_id, 2)
	t:eq(profile.subtitle_prefix.text, "Online")
	t:eq(profile.subtitle_suffix.text, "• Global")
	t:eq(profile.rating_value.text, "-")
	t:eq(profile.accuracy_value.text, "-")
	t:eq(profile.skill_values.speed.text, "-")

	-- leaderboards_changed refreshes the stats and truncates long board names.
	local api = screen.ui.api
	api.online.getLeaderboards = function()
		return {
			{id = 1, name = "4K", mode = "mania", rating_calc = "rizu"},
			{id = 2, name = "A very long online leaderboard name that cannot fit", mode = "mania", rating_calc = "rizu"},
		}
	end
	api.online.getLeaderboardStats = function(_, id)
		if id ~= 2 then return nil end
		return {
			leaderboard_id = 2, rank = 3, rating = 28.5, accuracy = 0.95, play_count = 12, play_time = 7200,
			skills = {speed = 27, stamina = 26, jacks = 25, technical = 29},
		}
	end
	api.online:emit("leaderboards_changed")
	screen:update(0)
	screen:flush()
	t:eq(profile.rating_value.text, "28.50")
	t:eq(profile.subtitle_prefix.text, "Rank #3")
	local long = profile.list_buttons[2]
	t:assert(long.shown_text:sub(-3) == "…", "long board name is truncated")
	local font = Resources.getFont("bold", 16)
	t:assert(font:getWidth(long.shown_text) <= long.width - 28, "truncated name fits the row")

	-- Back to local: the keymode list and its numbers return.
	source_button("local"):onMouseClick({button = 1} --[[@as gui.MouseClickEvent]]) ---@diagnostic disable-line: missing-fields
	t:eq(profile.source, "local")
	t:eq(#profile.list_buttons, 11)
	t:eq(profile.rating_value.text, "32.87")
	t:eq(profile.subtitle_prefix.text, "4K")
	t:eq(profile.subtitle_suffix.text, "• Local")
end

return test
