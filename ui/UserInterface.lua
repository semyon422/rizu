local RizuUserInterface = require("rizu.app.UserInterface")
local Resources = require("ui.Resources")
local Sounds = require("ui.Sounds")
local MainMenuV2 = require("ui.screens.main_menu_v2.MainMenuV2")
local SongSelect = require("ui.screens.song_select_v2.SongSelectV2")
local ChartLoading = require("ui.screens.chart_loading.ChartLoading")
local Gameplay = require("ui.screens.gameplay.Gameplay")
local Editor = require("ui.screens.editor.Editor")
local LocalResult = require("ui.screens.result_v2.LocalResult")
local Result = require("ui.screens.result_v2.ResultV2")
local LobbyList = require("ui.screens.lobby_list.LobbyList")
local Lobby = require("ui.screens.lobby.Lobby")
local MusicPlayer = require("ui.screens.music_player.MusicPlayer")
local Dlc = require("ui.screens.dlc.Dlc")
local Locations = require("ui.screens.locations.Locations")
local Welcome = require("ui.screens.welcome.Welcome")
local TestScreen = require("ui.test.TestScreen")
local ScreenManager = require("ui.ScreenManager")
local Overlay = require("ui.Overlay")
local Tooltip = require("ui.views.Tooltip")
local Registry = require("rizu.command.Registry")
local Colors = require("ui.Colors")
local FakeFilesystem = require("fs.FakeFilesystem")
local LoveFilesystem = require("fs.LoveFilesystem")
local UiConfig = require("ui.UiConfig")
local Settings = require("rizu.config.Settings")
local Localization = require("ui.localization.Localization")
local UiActions = require("ui.UiActions")
local Extensions = require("ui.Extensions")
local MapperatorinatorConfig = require("rizu.mapperatorinator.Config")
local MapperatorinatorWorkflow = require("rizu.mapperatorinator.Workflow")
local GlobalCommands = require("rizu.commands.GlobalCommands")
local DatabaseCommands = require("rizu.commands.DatabaseCommands")
local GameplayCommands = require("rizu.commands.GameplayCommands")
local LocationCommands = require("rizu.commands.LocationCommands")
local MultiplayerCommands = require("rizu.commands.MultiplayerCommands")
local OnlineCommands = require("rizu.commands.OnlineCommands")
local PackageCommands = require("rizu.commands.PackageCommands")
local PlayConfigCommands = require("rizu.commands.PlayConfigCommands")
local ResultCommands = require("rizu.commands.ResultCommands")
local SelectCommands = require("rizu.commands.SelectCommands")
local UiGlobalCommands = require("ui.commands.UiGlobalCommands")
local UiResultCommands = require("ui.commands.UiResultCommands")
local UiSelectCommands = require("ui.commands.UiSelectCommands")

-- The tree always works in a 1080-logical-tall coordinate system; the screen
-- scales to fit the actual window height.
local TARGET_HEIGHT = 1080

---@class ui.UserInterface : rizu.app.UserInterface
---@operator call: ui.UserInterface
---@field main_menu ui.screens.main_menu_v2.MainMenuV2
---@field song_select ui.screens.song_select_v2.SongSelectV2
---@field chart_loading ui.screens.chart_loading.ChartLoading
---@field gameplay ui.screens.gameplay.Gameplay
---@field editor ui.screens.editor.Editor
---@field result ui.screens.result_v2.ResultV2
---@field local_result ui.screens.result_v2.LocalResult
---@field lobby_list ui.screens.lobby_list.LobbyList
---@field lobby ui.screens.lobby.Lobby
---@field music_player ui.screens.music_player.MusicPlayer
---@field dlc ui.screens.dlc.Dlc
---@field locations ui.screens.locations.Locations
---@field welcome ui.screens.welcome.Welcome
---@field test_screen ui.test.TestScreen
---@field screen_manager ui.ScreenManager
---@field overlay ui.Overlay
---@field tooltip ui.views.Tooltip
---@field modal_manager ui.ModalManager
---@field command_registry rizu.command.Registry
---@field actions gui.input.ActionMap
---@field mapperatorinator_config rizu.config.Config
---@field mapperatorinator_workflow rizu.mapperatorinator.Workflow
---@field localization ui.localization.Localization
---@field skin_editor boolean
---@field welcome_transition_shown boolean? The main menu played its welcome transition this session
---@field play_options rizu.api.Play.StartOptions? What ChartLoading starts, set by loadSelectedChart()
---@field private prev_w number
---@field private prev_h number
local UserInterface = RizuUserInterface + {}

UserInterface.name = "default_user_interface_2026"
UserInterface.display_name = "Default User Interface 2026"

---@param game rizu.game.GameController
---@param mount_path string
function UserInterface:new(game, mount_path)
	RizuUserInterface.new(self, game, mount_path, ScreenManager())
	if self.api.fake then
		self.config = UiConfig(FakeFilesystem(), "ui.json")
	else
		self.config = UiConfig(LoveFilesystem(), "userdata/ui.json")
		if not self.config:load() then
			self.config:setBoolean(UiConfig.keys.show_welcome, true)
		end
	end
	self.localization = Localization(self.config:getChoice(UiConfig.keys.language))
	self.actions = UiActions.createMap(self.config)
	self.inputs:setActionMap(self.actions)
	self.skin_editor = false
	self.ui_result_commands = UiResultCommands(self)
	-- shortcut: preview supports only the screens in load(), move the rest behind ui.api to lift this
	if self.api.fake then return end
	self.command_registry = Registry()
	self.global_commands = GlobalCommands(game)
	self.database_commands = DatabaseCommands(game)
	self.gameplay_commands = GameplayCommands(game)
	self.location_commands = LocationCommands(game)
	self.multiplayer_commands = MultiplayerCommands(game)
	self.online_commands = OnlineCommands(game)
	self.package_commands = PackageCommands(game)
	self.play_config_commands = PlayConfigCommands(game)
	self.result_commands = ResultCommands(game)
	self.select_commands = SelectCommands(game)
	self.ui_global_commands = UiGlobalCommands(self)
	self.ui_select_commands = UiSelectCommands(game, self)
	self.mapperatorinator_config = MapperatorinatorConfig.create(LoveFilesystem())
	self.mapperatorinator_config:load()
	self.mapperatorinator_workflow = MapperatorinatorWorkflow(game, self)
end

---@param autoplay boolean
---@param skin_editor boolean
---@param keep_previous_visible boolean?
---@param replay boolean? Watch the local replay of a gamemode without scoring.
---@return boolean changed
function UserInterface:loadSelectedChart(autoplay, skin_editor, keep_previous_visible, replay)
	self.play_options = {autoplay = autoplay, replay = replay}
	self.skin_editor = skin_editor
	return self:setScreen(self.chart_loading, keep_previous_visible)
end

---@param screen gui.Screen?
---@param keep_previous_visible boolean?
---@return boolean changed
function UserInterface:setScreen(screen, keep_previous_visible)
	-- Without the game most screens do not exist; going to one of them does nothing.
	if not screen and self.api.fake then return false end
	return RizuUserInterface.setScreen(self, screen --[[@as gui.Screen]], keep_previous_visible)
end

function UserInterface:load()
	Resources.load()
	Sounds.load(self.api.settings)
	self.tooltip = Tooltip()
	if self.api.fake then
		self.main_menu = MainMenuV2(self)
		self.song_select = SongSelect(self)
		self.result = Result(self)
		self.local_result = LocalResult(self)
		self.welcome = Welcome(self)
		self.overlay = Overlay(self)
		self.modal_manager = self.overlay.modal_manager
		self.screen_manager:registerAll({self.main_menu, self.song_select, self.result, self.local_result, self.welcome})
		self.screen_manager:setOverlay(self.overlay)
	else
		self.main_menu = MainMenuV2(self)
		self.song_select = SongSelect(self)
		self.chart_loading = ChartLoading(self)
		self.gameplay = Gameplay(self)
		self.editor = Editor(self)
		self.result = Result(self)
		self.local_result = LocalResult(self)
		self.lobby_list = LobbyList(self)
		self.lobby = Lobby(self)
		self.music_player = MusicPlayer(self)
		self.dlc = Dlc(self)
		self.locations = Locations(self)
		self.welcome = Welcome(self)
		self.test_screen = TestScreen(self)
		self.overlay = Overlay(self)
		self.modal_manager = self.overlay.modal_manager
		self.screen_manager:registerAll({
			self.main_menu,
			self.song_select,
			self.chart_loading,
			self.gameplay,
			self.editor,
			self.result,
			self.local_result,
			self.lobby_list,
			self.lobby,
			self.music_player,
			self.dlc,
			self.locations,
			self.welcome,
			self.test_screen,
		})
		self.screen_manager:setOverlay(self.overlay)

		local registry = self.command_registry
		registry:pushContext("global", self.global_commands)
		registry:pushContext("database", self.database_commands)
		registry:pushContext("gameplay", self.gameplay_commands)
		registry:pushContext("location", self.location_commands)
		registry:pushContext("multiplayer", self.multiplayer_commands)
		registry:pushContext("online", self.online_commands)
		registry:pushContext("package", self.package_commands)
		registry:pushContext("play_config", self.play_config_commands)
		registry:pushContext("result", self.result_commands)
		registry:pushContext("select", self.select_commands)
		registry:pushContext("ui_global", self.ui_global_commands)
		registry:pushContext("ui_result", self.ui_result_commands)
		registry:pushContext("ui_select", self.ui_select_commands)

		for _, extend in ipairs(Extensions.list) do
			local ok, err = xpcall(extend, debug.traceback, self)
			if not ok then
				print(err)
				self.api.notifications:post("error", "plugin_ui_failed", "A plugin failed to extend the interface", tostring(err))
			end
		end
	end
	-- The default user interface plays the previews on every screen but gameplay.
	self.api.media:startPreview()

	local ww, wh = love.graphics.getDimensions()
	self.prev_w = ww
	self.prev_h = wh
	self:applyViewport(ww, wh)
	if self.config:getBoolean(UiConfig.keys.show_welcome) then
		self:setScreen(self.welcome)
	elseif self.api.settings:getBoolean(Settings.keys.select.open_on_startup) then
		self:setScreen(self.song_select)
	else
		self:setScreen(self.main_menu)
	end
	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)
end

---@param dt number
function UserInterface:update(dt)
	if self:windowDimensionsChanged() then
		local ww, wh = love.graphics.getDimensions()
		self:applyViewport(ww, wh)
	end

	if self.mapperatorinator_workflow then self.mapperatorinator_workflow:update(dt) end
	RizuUserInterface.update(self, dt)
end

function UserInterface:draw()
	love.graphics.clear(Colors.background)
	RizuUserInterface.draw(self)
end

function UserInterface:unload()
	self.config:save()
	if self.mapperatorinator_config then self.mapperatorinator_config:save() end
	RizuUserInterface.unload(self)
end

---@private
---@param w number
---@param h number
function UserInterface:applyViewport(w, h)
	local scale = h / TARGET_HEIGHT
	self.screen_manager:resize(w, h, scale)
	Resources.setUIScale(scale)
	Resources.setFontScale(1)
end

---@private
---@return boolean
function UserInterface:windowDimensionsChanged()
	local ww, wh = love.graphics.getDimensions()
	local pw, ph = self.prev_w, self.prev_h
	self.prev_w = ww
	self.prev_h = wh
	return ww ~= pw or wh ~= ph
end

return UserInterface
