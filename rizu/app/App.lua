local class = require("class")

local DiscordModel = require("rizu.app.DiscordModel")
local WindowModel = require("rizu.app.WindowModel")
local ScreenshotModel = require("rizu.app.ScreenshotModel")
local Playback = require("rizu.engine.audio.Playback")
local bass = require("bass")
local OutputConfig = require("rizu.engine.audio.OutputConfig")
local ThreadedPlayer = require("rizu.preview.ThreadedPlayer")
local Settings = require("rizu.config.Settings")
local AudioModel = require("rizu.app.AudioModel")

---@class rizu.App
---@operator call: rizu.App
---@field saved_volume integer? Stream volume to restore when focus returns
local App = class()

---@param persistence sphere.Persistence
function App:new(persistence)
	self.audioModel = AudioModel()
	self.discordModel = DiscordModel(persistence.settings)
	self.screenshotModel = ScreenshotModel()
	self.windowModel = WindowModel(persistence.settings)

	self.persistence = persistence
end

---@param notifications rizu.notifications.Notifications
function App:load(notifications)
	self.notifications = notifications
	self.discordModel:load()

	local keys = Settings.keys.audio
	local settings = self.persistence.settings
	local backend = settings:getChoice(keys.backend) --[[@as rizu.AudioBackend]]
	local device_id, device_warning = self.audioModel:findDeviceId(backend)
	if device_warning then
		print("AudioModel: " .. device_warning)
	end
	local device = AudioModel.getDeviceConfig(
		settings:getChoice(keys.device_preset),
		settings:getNumber(keys.device_period),
		settings:getNumber(keys.device_buffer),
		settings:getChoice(keys.device_period_samples),
		backend
	)
	self.audioModel:load(device, device_id, backend, settings:getStringMap(keys.devices)[backend])
	---@type integer
	local active_device = bass.BASS_GetDevice()
	if active_device > 0 or self.audioModel.worker_only then Playback.start(active_device) end
	if self.audioModel.startup_warning then
		notifications:post({kind = "error", type = "audio_fallback", title = "Audio output changed", text = self.audioModel.startup_warning})
	end
	self.windowModel:load()
end

---@param device integer
---@return string? error
local function startOutput(device)
	Playback.start(device)
	while Playback.thread and not Playback.state do
		Playback.poll()
		if not Playback.state then love.timer.sleep(0.001) end
	end
	return Playback.error
end

---@param key string
---@param preview rizu.preview.PreviewModel
---@return boolean, string?
function App:setAudioDevice(key, preview)
	local model = self.audioModel
	local previous = OutputConfig.get()
	---@type integer
	local old = bass.BASS_GetDevice()
	local id ---@type integer?
	if key ~= "" then
		id = model:lookupDevice(key)
		if not id then return false, "Audio device unavailable" end
	elseif not model.worker_only then
		local devices = bass.getDevices()
		id = AudioModel.resolveDeviceId(model.backend, devices)
		if not id then
			for _, d in ipairs(devices) do
				if d.default and d.enabled then id = d.id break end
			end
		end
	end

	local target = old
	if not model.worker_only and id ~= old then
		if bass.BASS_Init(id or -1, 44100, 0, nil, nil) == 0 then
			return false, "Could not open audio device"
		end
		target = bass.BASS_GetDevice() --[[@as integer]]
		if bass.BASS_Start() == 0 then
			bass.BASS_Free()
			bass.BASS_SetDevice(old)
			return false, "Could not start audio device"
		end
	end
	local player = preview:getAudioPlayer()
	local position = player:getPosition()
	Playback.stop()
	if model.worker_only then
		OutputConfig.set({backend = previous.backend, period = previous.period, buffer = previous.buffer, device_id = id})
	end
	local err = startOutput(target)
	if err then
		if target ~= old then
			bass.BASS_Free()
			bass.BASS_SetDevice(old)
		end
		OutputConfig.set(previous)
		startOutput(old)
	elseif target ~= old then
		bass.BASS_SetDevice(old)
		bass.BASS_Free()
		bass.BASS_SetDevice(target)
	end
	if Playback.thread then
		local settings = self.persistence.settings
		local keys = Settings.keys.audio
		Playback.send({op = "ui_volume", volume = settings:getNumber(keys.volume_master) * settings:getNumber(keys.volume_ui)})
		if self.saved_volume then Playback.send({op = "mute", muted = true}) end
		if ThreadedPlayer * player then
			---@cast player rizu.preview.ThreadedPlayer
			player:reload(position)
		end
	end
	if err then return false, err end
	model.selected = key
	model.startup_warning = nil
	local settings = self.persistence.settings
	local devices = settings:getStringMap(Settings.keys.audio.devices)
	devices[model.backend] = key ~= "" and key or nil
	settings:setStringMap(Settings.keys.audio.devices, devices)
	return true
end

function App:unload()
	Playback.stop()
	self.discordModel:unload()
end

function App:updateMute()
	local bass_config = require("bass.config")
	local option = bass_config.BASS_CONFIG_GVOL_STREAM
	local mute = self.persistence.settings:getBoolean(Settings.keys.misc.mute_on_unfocus) and not love.window.hasFocus()
	if mute == (self.saved_volume ~= nil) then
		return
	end
	Playback.send({op = "mute", muted = mute})
	if mute then
		self.saved_volume = bass.BASS_GetConfig(option)
		bass.BASS_SetConfig(option, 0)
	else
		bass.BASS_SetConfig(option, self.saved_volume)
		self.saved_volume = nil
	end
end

---@param client rizu.OnlineClient
function App:update(client)
	Playback.poll()
	if Playback.error then
		local message = Playback.error
		Playback.error = nil
		if self.audioModel.worker_only then
			local model = self.audioModel
			model:load(model.device, nil, "bass_default")
			---@type integer
			local device = bass.BASS_GetDevice()
			model.startup_warning = message .. ". " .. (model.startup_warning or "Using BASS default.")
			if device > 0 then
				Playback.start(device)
				if self.saved_volume then Playback.send({op = "mute", muted = true}) end
			end
			self.notifications:post({kind = "error", type = "audio_fallback", title = "Audio output changed", text = model.startup_warning})
		else
			self.notifications:post({
				kind = "error", type = "audio_worker_failed", title = "Audio worker stopped",
				text = message .. ". New playback will use direct BASS output.",
			})
		end
	end
	self:updateMute()
	self.discordModel:update(client)
	self.windowModel:update()
end

---@param event table
function App:receive(event)
	self.windowModel:receive(event)
end

return App
