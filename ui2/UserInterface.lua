local RizuUserInterface = require("rizu.app.UserInterface")
local ScreenManager = require("ui2.ScreenManager")
local Overlay = require("ui2.Overlay")

---@class ui2.UserInterface : rizu.app.UserInterface
---@operator call: ui2.UserInterface
---@field screen_manager ui2.ScreenManager
---@field overlay ui2.Overlay
---@field song_select ui2.screens.SongSelect
---@field chart_loading ui2.screens.ChartLoading
---@field gameplay ui2.screens.Gameplay
---@field editor ui2.screens.Editor
---@field result ui2.screens.Result
---@field local_result ui2.screens.LocalResult
---@field lobby_list ui2.screens.LobbyList
---@field lobby ui2.screens.Lobby
---@field music_player ui2.screens.MusicPlayer
---@field dlc ui2.screens.Dlc
---@field locations ui2.screens.Locations
---@field welcome ui2.screens.Welcome
---@field test_screen ui2.screens.TestScreen
---@field main_menu ui2.screens.MainMenu
local UserInterface = RizuUserInterface + {}

UserInterface.name = "ui2"
UserInterface.display_name = "Rizu UI2"

---@param game rizu.game.GameController
---@param mount_path string
function UserInterface:new(game, mount_path)
	RizuUserInterface.new(self, game, mount_path, ScreenManager())
end

function UserInterface:load()
	self.screen_manager.viewport:load()
	self.song_select = require("ui2.screens.SongSelect")(self)
	self.chart_loading = require("ui2.screens.ChartLoading")(self)
	self.gameplay = require("ui2.screens.Gameplay")(self)
	self.editor = require("ui2.screens.Editor")(self)
	self.result = require("ui2.screens.Result")(self)
	self.local_result = require("ui2.screens.LocalResult")(self)
	self.lobby_list = require("ui2.screens.LobbyList")(self)
	self.lobby = require("ui2.screens.Lobby")(self)
	self.music_player = require("ui2.screens.MusicPlayer")(self)
	self.dlc = require("ui2.screens.Dlc")(self)
	self.locations = require("ui2.screens.Locations")(self)
	self.welcome = require("ui2.screens.Welcome")(self)
	self.test_screen = require("ui2.screens.TestScreen")(self)
	self.main_menu = require("ui2.screens.MainMenu")(self)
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

return UserInterface
