local class = require("class")
local Playback = require("rizu.engine.audio.Playback")

--[[
The program around the game: which user interface runs, the audio device, screenshots.

	local app = ui.api.app
	for _, interface in ipairs(app:getUserInterfaces()) do ... end
	app:setUserInterface("rizu")
	app:requestReload()
]]

---A user interface the game can run.
---@class rizu.api.UserInterfaceInfo
---@field name string Unique id, for setUserInterface().
---@field display_name string

---What the audio device is doing. Sizes are in milliseconds.
---@class rizu.api.AudioStatus
---@field latency number
---@field min_buffer number
---@field period number
---@field buffer number
---@field device_id integer
---@field device_name string
---@field device_driver string "" when the system does not say.
---@field warning string? Why the chosen device could not be used.
---@field transport string? "BASS", "SDL3" or "BASSWASAPI".
---@field queued_ms number? SDL3 or BASSWASAPI.
---@field underruns integer? SDL3 only.

---@class rizu.api.App
---@operator call: rizu.api.App
---@field private game rizu.game.GameController
local App = class()

---@param game rizu.game.GameController
function App:new(game)
	self.game = game
end

---@return rizu.api.UserInterfaceInfo[]
function App:getUserInterfaces()
	return self.game.user_interface_manager:getUserInterfaces() --[[@as rizu.api.UserInterfaceInfo[] ]]
end

---@param name string One of getUserInterfaces(). Takes effect after requestReload().
function App:setUserInterface(name) self.game.user_interface_manager:setUserInterface(name) end

---@param name string
---@return string? display_name nil for an unknown name
function App:getUserInterfaceDisplayName(name)
	return self.game.user_interface_manager:getUserInterfaceDisplayName(name)
end

---Unloads this user interface and loads the selected one, after the current frame.
function App:requestReload() self.game.user_interface_manager:requestReload() end

---@return rizu.api.AudioStatus
function App:getAudioStatus() return self.game.app.audioModel:getStatus() end

---@param game rizu.game.GameController
---@return boolean
local function canChangeAudioDevice(game)
	return Playback.thread ~= nil and game.gameplayInteractor:getState() == "empty"
		and not game.editorModel:isLoaded()
end

---Only available outside gameplay. The empty key selects the backend default.
---@return rizu.api.AudioDevice[]?, string?
function App:getAudioDevices()
	if not canChangeAudioDevice(self.game) then
		return nil
	end
	local model = self.game.app.audioModel
	local ok, devices = pcall(model.getDevices, model)
	if ok then return devices, model.selected end
end

---@param key string
---@return boolean, string?
function App:setAudioDevice(key)
	if not canChangeAudioDevice(self.game) then
		return false, "Cannot change audio output now"
	end
	local app = self.game.app
	local ok, switched, err = pcall(app.setAudioDevice, app, key, self.game.previewModel)
	if not ok then return false, tostring(switched) end
	return switched, err
end

---Saves what is on the screen as a picture.
---@param open boolean Show the folder with the picture afterwards.
function App:takeScreenshot(open) self.game.app.screenshotModel:capture(open) end

return App
