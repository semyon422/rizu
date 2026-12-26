local RizuUserInterface = require("rizu.app.UserInterface")
local ScreenManager = require("ui.ScreenManager")
local Overlay = require("ui.Overlay")
local Sounds = require("ui.Sounds")

---@class ui.UserInterface : rizu.app.UserInterface
---@operator call: ui.UserInterface
---@field screen_manager ui.ScreenManager
---@field overlay ui.Overlay
---@field song_select ui.screens.SongSelect
---@field chart_loading ui.screens.ChartLoading
---@field gameplay ui.screens.Gameplay
---@field editor ui.screens.Editor
---@field result ui.screens.Result
---@field local_result ui.screens.LocalResult
---@field lobby_list ui.screens.LobbyList
---@field lobby ui.screens.Lobby
---@field music_player ui.screens.MusicPlayer
---@field dlc ui.screens.Dlc
---@field locations ui.screens.Locations
---@field welcome ui.screens.Welcome
---@field test_screen ui.screens.TestScreen
---@field main_menu ui.screens.MainMenu
local UserInterface = RizuUserInterface + {}

UserInterface.name = "rizu"
UserInterface.display_name = "Rizu"

---@param game rizu.game.GameController
---@param mount_path string
function UserInterface:new(game, mount_path)
	RizuUserInterface.new(self, game, mount_path, ScreenManager())
end

function UserInterface:load()
	Sounds.load(self.api.settings)
	self.screen_manager.viewport:load()
	self.song_select = require("ui.screens.SongSelect")(self)
	self.chart_loading = require("ui.screens.ChartLoading")(self)
	self.gameplay = require("ui.screens.Gameplay")(self)
	self.editor = require("ui.screens.Editor")(self)
	self.result = require("ui.screens.Result")(self)
	self.local_result = require("ui.screens.LocalResult")(self)
	self.lobby_list = require("ui.screens.LobbyList")(self)
	self.lobby = require("ui.screens.Lobby")(self)
	self.music_player = require("ui.screens.MusicPlayer")(self)
	self.dlc = require("ui.screens.Dlc")(self)
	self.locations = require("ui.screens.Locations")(self)
	self.welcome = require("ui.screens.Welcome")(self)
	self.test_screen = require("ui.screens.TestScreen")(self)
	self.main_menu = require("ui.screens.MainMenu")(self)
	self.overlay = Overlay()
	local manager = self.screen_manager
	manager:registerAll({
		self.main_menu, self.song_select, self.chart_loading, self.gameplay, self.editor,
		self.result, self.local_result, self.lobby_list, self.lobby, self.music_player,
		self.dlc, self.locations, self.welcome, self.test_screen,
	})
	manager:setOverlay(self.overlay)
	local size = manager.viewport.gate.built
	if size then manager:resize(size) end
	self:setScreen(self.main_menu)
end

function UserInterface:unload()
	RizuUserInterface.unload(self)
	Sounds.unload()
end

return UserInterface
