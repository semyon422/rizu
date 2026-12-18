local class = require("class")
local OnlineModel = require("rizu.online.OnlineModel")
local ModifierSelectModel = require("sphere.models.ModifierSelectModel")
local InputModel = require("sphere.models.InputModel")
local ChartSelector = require("rizu.select.ChartSelector")
local RemoteAssetCache = require("rizu.library.RemoteAssetCache")
local RemoteCatalogLoader = require("rizu.library.RemoteCatalogLoader")
local RemoteChartFiles = require("rizu.library.RemoteChartFiles")
local ScoreSelector = require("rizu.select.ScoreSelector")
local CollectionSelector = require("rizu.select.CollectionSelector")
local MultiplayerModel = require("rizu.online.MultiplayerModel")
local EditorInput = require("rizu.editor.EditorInput")
local EditorModel = require("rizu.editor.EditorModel")
local TimeRateModel = require("sphere.models.TimeRateModel")
local PauseModel = require("sphere.models.PauseModel")
local JoystickModel = require("sphere.models.JoystickModel")
local OffsetController = require("sphere.controllers.gameplay.OffsetController")
local SelectionCoordinator = require("rizu.select.SelectionCoordinator")
local ModifierCoordinator = require("rizu.select.ModifierCoordinator")
local LibraryDropManager = require("rizu.library.LibraryDropManager")
local ChartExporter = require("rizu.library.ChartExporter")
local SelectionActions = require("rizu.select.SelectionActions")
local LocationDirectoryOpener = require("rizu.select.services.LocationDirectoryOpener")
local ModifierConfigPersistence = require("rizu.select.services.ModifierConfigPersistence")
local ResultController = require("sphere.controllers.ResultController")
local MultiplayerController = require("sphere.controllers.MultiplayerController")
local EditorController = require("rizu.editor.EditorController")

local BackgroundModel = require("sphere.ui.BackgroundModel")
local PreviewModel = require("rizu.preview.PreviewModel")

local Persistence = require("sphere.persistence.Persistence")
local App = require("rizu.app.App")
local UserInterfaceManager = require("rizu.app.UserInterfaceManager")

local PackageManager = require("rizu.pkg.PackageManager")
local SeaClient = require("rizu.online.SeaClient")
local OnlineClient = require("rizu.online.OnlineClient")
local OnlineWrapper = require("rizu.online.OnlineWrapper")
local NetworkService = require("rizu.net.NetworkService")
local AvatarCache = require("rizu.online.AvatarCache")
local GameAi = require("rizu.ai.GameAi")
local DifftablesSync = require("sea.difftables.DifftablesSync")
local ClientRemote = require("sea.app.remotes.ClientRemote")
local ClientRemoteValidation = require("sea.app.remotes.ClientRemoteValidation")

local ComputeContext = require("sea.compute.ComputeContext")
local ReplayBaseConfigurator = require("rizu.gameplay.ReplayBaseConfigurator")

local LoveFilesystem = require("fs.LoveFilesystem")
local LoveTimer = require("time.LoveTimer")

local GameplayInteractor = require("rizu.gameplay.GameplayInteractor")
local GameInteractor = require("rizu.game.GameInteractor")
local GameApi = require("rizu.api.GameApi")
local Notifications = require("rizu.notifications.Notifications")
local GameNotifications = require("rizu.notifications.GameNotifications")

local ResourceLoader = require("rizu.files.ResourceLoader")
local ResourceFinder = require("rizu.files.ResourceFinder")
local SkinRegistry = require("rizu.skin.SkinRegistry")

local Gamemodes = require("rizu.gameplay.Gamemodes")

local GlobalTimer = require("rizu.game.GlobalTimer")

local MultiplayerClient = require("sea.multi.MultiplayerClient")
local ChatClient = require("sea.chat.ChatClient")
local Settings = require("rizu.config.Settings")

local DlcManager = require("rizu.dlc.DlcManager")

---@class rizu.game.GameController
---@operator call: rizu.game.GameController
---@field aiToolFailureLog rizu.ai.ToolFailureLog?
---@field aiProviderManager rizu.ai.ProviderManager?
---@field aiChatModel rizu.ai.ChatModel?
---@field needleModel rizu.ai.NeedleModel?
---@field needleGpuProbe rizu.ai.NeedleGpuProbe?
---@field needleGpuEncoderProbe rizu.ai.NeedleGpuEncoderProbe?
---@field mcpServer mcp.Server?
local GameController = class()

---@param network rizu.NetworkService?
function GameController:new(network)
	self.fs = LoveFilesystem()

	self.rhythm_engine = Gamemodes.mania:createEngine()
	self.network = network or NetworkService()
	self.avatar_cache = AvatarCache(self.network)

	self.packageManager = PackageManager(self.network)

	self.persistence = Persistence()
	self.settings = self.persistence.settings
	self.app = App(self.persistence)
	self.user_interface_manager = UserInterfaceManager(self)

	self.library = self.persistence.library
	self.configModel = self.persistence.configModel
	self.fileFinder = self.persistence.fileFinder
	self.difficultyModel = self.persistence.difficultyModel
	self.dlcManager = DlcManager(self.library, self.network)

	self.online_client = OnlineClient()
	self.multiplayer_client = MultiplayerClient()
	self.chat_client = ChatClient(nil, function()
		return self.settings:getBoolean(Settings.keys.misc.censor_chat)
	end)
	self.client_remote = ClientRemoteValidation(ClientRemote(self.online_client, self.library, self.multiplayer_client, self.chat_client))
	self.seaClient = SeaClient(self.online_client, self.client_remote, self.network)
	self.difftables_sync = DifftablesSync(self.seaClient.remote.difftables, self.library.difftablesRepo)
	self.online_wrapper = OnlineWrapper(self.online_client, self.seaClient.remote)

	self.onlineModel = OnlineModel(self.configModel, self.seaClient)

	self.multiplayer_client.server_remote = self.seaClient.remote
	self.chat_client.server_remote = self.seaClient.remote

	self.skinRegistry = SkinRegistry(self.fs, self.settings)
	self.inputModel = InputModel(self.configModel)
	self.pauseModel = PauseModel(self.settings, self.rhythm_engine)
	self.editorInput = EditorInput()
	self.editorModel = EditorModel({
		settings = self.settings,
		fs = self.fs,
		input = self.editorInput,
	})
	self.computeContext = ComputeContext()
	self.replayBaseConfigurator = ReplayBaseConfigurator(self.settings)

	self.multiplayer_client.configurator = self.replayBaseConfigurator

	self.timeRateModel = TimeRateModel(self.replayBaseConfigurator)
	self.modifierSelectModel = ModifierSelectModel(self.replayBaseConfigurator)
	self.timeRateModel:onChanged(function() self.modifierSelectModel:change() end)
	self.collectionSelector = CollectionSelector(
		self.configModel,
		self.settings,
		self.library
	)
	self.chartSelector = ChartSelector(
		self.configModel,
		self.settings,
		self.library,
		self.fs,
		self.collectionSelector,
		LoveTimer()
	)
	self.scoreSelector = ScoreSelector(
		self.configModel,
		self.settings,
		self.library,
		self.onlineModel,
		self.replayBaseConfigurator,
		self.chartSelector.state
	)

	self.multiplayerModel = MultiplayerModel(
		self.library,
		self.rhythm_engine,
		self.configModel,
		self.chartSelector,
		self.onlineModel,
		self.dlcManager,
		self.multiplayer_client
	)
	self.joystickModel = JoystickModel(self.settings)
	self.offsetController = OffsetController(self.library, self.computeContext, self.settings)

	self.discordModel = self.app.discordModel
	self.windowModel = self.app.windowModel

	self.remoteAssetCache = RemoteAssetCache(self.network, self.fs)
	self.remoteChartFiles = RemoteChartFiles(self.library, self.remoteAssetCache, self.fs)

	self.backgroundModel = BackgroundModel(self.network, nil, self.remoteAssetCache)
	self.previewModel = PreviewModel(
		self.settings,
		self.replayBaseConfigurator,
		self
	)

	self.selectionCoordinator = SelectionCoordinator(
		self.chartSelector,
		self.scoreSelector,
		self.collectionSelector,
		self.backgroundModel,
		self.previewModel,
		RemoteCatalogLoader(self.network, self.fs)
	)
	self.modifierCoordinator = ModifierCoordinator(
		self.chartSelector,
		self.scoreSelector,
		self.modifierSelectModel,
		ModifierConfigPersistence(self.configModel),
		self.multiplayerModel,
		self.replayBaseConfigurator,
		self.previewModel
	)
	self.libraryDropManager = LibraryDropManager(self.library, self.skinRegistry)
	self.chartExporter = ChartExporter(self.library)
	self.selectionActions = SelectionActions(
		self.chartSelector,
		self.library,
		self.onlineModel,
		LocationDirectoryOpener()
	)

	self.resultController = ResultController(self)
	self.multiplayerController = MultiplayerController(
		self.multiplayerModel,
		self.configModel,
		self.chartSelector
	)
	self.resource_finder = ResourceFinder(self.fs)
	self.resource_loader = ResourceLoader(self.fs, self.resource_finder)

	self.editorController = EditorController({
		chartSelector = self.chartSelector,
		editorModel = self.editorModel,
		settings = self.settings,
		windowModel = self.windowModel,
		library = self.library,
		fileFinder = self.fileFinder,
		previewModel = self.previewModel,
		resource_finder = self.resource_finder,
		resource_loader = self.resource_loader,
		fs = self.fs,
		isModifierApplyRequested = function()
			return self.editorInput:isModifierApplyRequested()
		end,
	})

	self.gameplayInteractor = GameplayInteractor(self)
	self.gameInteractor = GameInteractor(self)
	self.notifications = Notifications()
	self.api = GameApi(self)
	GameNotifications.connect(self)

	self.global_timer = GlobalTimer()
end

function GameController:load()
	self.packageManager:load()
	self.gameplayInteractor:loadReplayStores()

	self.persistence:load()
	-- After a calculator change every difficulty and pattern is computed again in the background.
	self.library:updateDifficulties(self.settings)
	-- After an update every score is computed again in the background, and it stores the hits too.
	self.library:updateScores(self.settings)
	-- Scores saved before their hits were stored get them in the background.
	self.library:updateHits(self.settings)
	self.network:setProxy(self.configModel.configs.network.socks5)

	GameAi.load(self)
	self.app:load()

	self.user_interface_manager:load()

	self.replayBaseConfigurator:importReplayBase(self.configModel.configs.play)
	self.modifierSelectModel:updateAdded()

	local server_url = self.onlineModel:getServerUrl()
	self.seaClient:load(server_url, function()
		self.onlineModel.authManager:checkSession()
		self.online_wrapper:updateLeaderboards()
		if not love.filesystem.read("disable_difftables_sync.txt") then
			print("sync difftables", self.difftables_sync:sync())
		end
	end)

	self.skinRegistry:load()
	self.dlcManager:load()
	self.collectionSelector:load()
	self.selectionCoordinator:load()
	self.modifierCoordinator:load()

	self.multiplayerController:load()

	self.multiplayerModel:connect()

	self.backgroundModel:load()
end

function GameController:unload()
	GameAi.unload(self)
	self.gameplayInteractor:unloadGameplay()
	self.offsetController:unload()
	self.network:cancelStreams("unload")
	self.seaClient:unload()
	self.previewModel:release()
	self.dlcManager:unload()
	self.library:stopThread()

	self.selectionCoordinator:unload()
	self.modifierCoordinator:unload()
	self.multiplayerController:unload()
	self.ui:unload()
	self.app:unload()
	self.persistence:unload()
end

---@param dt number
function GameController:update(dt)
	self.user_interface_manager:update()
	self.app:update()
	self.network:update()
	GameAi.update(self)

	self.selectionCoordinator:update(function() self.modifierCoordinator:applySelectionModifierMeta() end)
	self.modifierCoordinator:update()

	self.joystickModel:update(dt)

	self.multiplayerController:update()
	self.gameplayInteractor:update(dt)
	self.dlcManager:update()

	self.library:update()
	self.seaClient:update()

	self.backgroundModel:update()
	self.previewModel:update(dt)
	self.ui:update(dt)
end

---@param mode string?
---@param replay_base (rizu.gameplay.ReplayBase|sea.ReplayBase)?
function GameController:recreateRhythmEngine(mode, replay_base)
	self.resultController:clearReplay()
	if self.rhythm_engine then
		self.rhythm_engine:unload()
	end
	self.rhythm_engine = Gamemodes[mode or "mania"]:createEngine(replay_base)
	self.pauseModel:setRhythmEngine(self.rhythm_engine)
	self.offsetController:setRhythmEngine(self.rhythm_engine)
end

---@param ui gui.UserInterface
function GameController:setUI(ui)
	if self.ui then
		self.ui:unload()
		self.gameplayInteractor:unloadGameplay()
		self.previewModel:stop()
	end

	self.ui = ui
	self.ui:load()
end

function GameController:draw()
	self.ui:draw()
end

---@param event table
function GameController:receive(event)
	if event.name == "update" then
		self:update(event[1])
		return
	elseif event.name == "draw" then
		self:draw()
		return
	elseif event.name == "quit" then
		self:unload()
		return
	end

	if event.name == "framestarted" then
		self.global_timer:setTime(event.time)
	end

	self.libraryDropManager:receive(event)

	self.ui:receive(event)
	self.app:receive(event)
	self.joystickModel:receive(event)
end

return GameController
