local class = require("class")
local ffi = require("ffi")
local bass = require("bass")
local bass_config = require("bass.config")
local OutputConfig = require("rizu.engine.audio.OutputConfig")
local Device = require("audio.Device")
local sdl = require("sdl3.audio")

-- BASS locks the device name encoding at first enumeration or initialization.
if jit.os == "Windows" then
	bass.BASS_SetConfig(bass_config.BASS_CONFIG_UNICODE, 1)
end

---@alias rizu.AudioDevicePreset "system"|"safe"|"balanced"|"low_latency"|"experimental"|"custom"

---@class rizu.AudioDeviceConfig
---@field period number Milliseconds or negative sample count for BASS
---@field buffer number
---@field minimum_buffer boolean?

---@class rizu.BassDeviceInfo: ffi.cdata*
---@field latency number
---@field minbuf number
---@field freq number

---@class rizu.AudioModel
---@operator call: rizu.AudioModel
local AudioModel = class()

---@type {[rizu.AudioDevicePreset]: rizu.AudioDeviceConfig}
AudioModel.device_presets = {
	safe = {period = 10, buffer = 40},
	balanced = {period = 5, buffer = 20},
	low_latency = {period = 5, buffer = 10},
	experimental = {period = 2, buffer = 5, minimum_buffer = true},
}

---@param preset rizu.AudioDevicePreset
---@param custom_period number
---@param custom_buffer number
---@param period_samples string?
---@param backend rizu.AudioBackend?
---@return rizu.AudioDeviceConfig
function AudioModel.getDeviceConfig(preset, custom_period, custom_buffer, period_samples, backend)
	local config = AudioModel.device_presets[preset]
	if config then
		return {period = config.period, buffer = config.buffer, minimum_buffer = config.minimum_buffer}
	end
	assert(preset == "system" or preset == "custom", "Unknown audio device preset: " .. tostring(preset))
	if preset == "custom" and jit.os == "Linux" and (backend == "bass_default" or backend == "pipewire_low_latency") then
		local samples = tonumber(period_samples)
		if samples then
			custom_period = -samples
		end
	end
	return {period = custom_period, buffer = custom_buffer}
end

---@param backend rizu.AudioBackend
---@param devices bass.Device[]
---@return integer? device_id
---@return string? warning
function AudioModel.resolveDeviceId(backend, devices)
	if OutputConfig.isBassWasapi(backend) or backend == "sdl3_wasapi" then
		if jit.os ~= "Windows" then
			return nil, "WASAPI is only available on Windows. Using the default output device."
		end
		return nil
	end
	if backend == "bass_default" or OutputConfig.isSdl(backend) then
		if backend == "sdl3_pipewire" and jit.os ~= "Linux" then
			return nil, "SDL3 PipeWire is only available on Linux; using the default output device."
		end
		return nil
	end
	assert(backend == "pipewire_low_latency", "Unknown audio backend: " .. tostring(backend))
	if jit.os ~= "Linux" then
		return nil, "PipeWire low latency is only available on Linux; using the default output device."
	end
	for _, device in ipairs(devices) do
		if device.enabled and device.driver == "pipewire" then
			return device.id
		end
	end
	return nil, "The PipeWire ALSA plugin is unavailable; using the default output device."
end

---@alias rizu.api.AudioDevice audio.Device

---@return rizu.api.AudioDevice[]
function AudioModel:getDevices()
	local backend = OutputConfig.get().backend
	if OutputConfig.isSdl(backend) then return sdl.getPlaybackDevices() end
	if OutputConfig.isBassWasapi(backend) then
		return require("bass.wasapi").getPlaybackDevices()
	end
	return bass.getPlaybackDevices()
end

---@param key string
---@return integer?
function AudioModel:lookupDevice(key)
	return Device.lookup(self:getDevices(), key)
end

---@private
---@param key string?
---@return integer?
function AudioModel:restoreDevice(key)
	if not key then return end
	local ok, id = pcall(self.lookupDevice, self, key)
	if ok and id then
		self.selected = key
		return id
	end
	self.startup_warning = "Saved output unavailable. Using the default device."
end

---@param backend rizu.AudioBackend
---@return integer? device_id
---@return string? warning
function AudioModel:findDeviceId(backend)
	local device_id, warning = AudioModel.resolveDeviceId(backend, bass.getDevices())
	self.startup_warning = warning
	return device_id, warning
end

---@param device rizu.AudioDeviceConfig
local function configurePipeWireLatency(device)
	if jit.os ~= "Linux" then
		return
	end
	pcall(ffi.cdef, "int setenv(const char *name, const char *value, int overwrite);")
	local target_frames = device.period < 0 and -device.period or device.buffer / 1000 * 48000
	local quantum = 2 ^ math.floor(math.log(target_frames) / math.log(2) + 0.5)
	quantum = math.max(8, math.min(2048, quantum))
	ffi.C.setenv("PIPEWIRE_LATENCY", quantum .. (device.period < 0 and "/44100" or "/48000"), 1)
end

---@return rizu.api.AudioStatus
function AudioModel:getStatus()
	local runtime = OutputConfig.getRuntimeStatus()
	local status = runtime and runtime.device or self.sdl_status
	if status then
		local wasapi = OutputConfig.isBassWasapi(OutputConfig.get().backend)
		local period = runtime and runtime.period_ms or status.sample_frames / status.sample_rate * 1000
		local queue = runtime and runtime.target_queue_ms or math.max(self.device.buffer - period, period)
		return {
			latency = math.floor((queue + period) * 10 + 0.5) / 10,
			min_buffer = math.floor(period * 10 + 0.5) / 10,
			period = math.floor(period * 10 + 0.5) / 10,
			buffer = math.floor(queue * 10 + 0.5) / 10,
			device_id = status.id,
			device_name = status.name,
			device_driver = status.driver,
			warning = self.startup_warning,
			queued_ms = runtime and runtime.queued_ms or 0,
			underruns = runtime and runtime.underruns,
			transport = wasapi and "BASSWASAPI" or "SDL3",
		}
	end
	local info = bass.getInfo()
	---@cast info rizu.BassDeviceInfo
	local device_id = tonumber(bass.BASS_GetDevice())
	local device_name = "Unknown"
	local device_driver = ""
	for _, device in ipairs(bass.getDevices()) do
		if device.id == device_id then
			device_name = device.name or device_name
			device_driver = device.driver or device_driver
			break
		end
	end
	local period = assert(tonumber(bass.BASS_GetConfig(bass_config.BASS_CONFIG_DEV_PERIOD)))
	if period < 0 then
		local rate = tonumber(info.freq)
		period = math.floor(-period * 100000 / (rate > 0 and rate or 44100) + 0.5) / 100
	end
	return {
		latency = tonumber(info.latency),
		min_buffer = tonumber(info.minbuf),
		period = period,
		buffer = assert(tonumber(bass.BASS_GetConfig(bass_config.BASS_CONFIG_DEV_BUFFER))),
		device_id = device_id,
		device_name = device_name,
		device_driver = device_driver,
		warning = self.startup_warning,
		transport = "BASS",
	}
end

---@param milliseconds number
---@return integer frames
local function getSdlSampleFrames(milliseconds)
	local target = math.max(1, milliseconds / 1000 * 44100)
	local exponent = math.floor(math.log(target) / math.log(2))
	return math.max(32, math.min(2048, 2 ^ exponent))
end

---A device can pass BASS_Init yet be unable to start its output (e.g. a disabled
---or missing Windows endpoint), which makes every BASS_ChannelPlay fail with
---BASS_ERROR_START. Treat that as an init failure so the caller falls back.
---@param device_id integer?
---@return boolean
local function initStartedDevice(device_id)
	bass.init(device_id)
	if tonumber(bass.BASS_GetDevice()) <= 0 then
		return false
	end
	if bass.BASS_Start() ~= 0 then
		return true
	end
	print("AudioModel: audio output failed to start")
	bass.BASS_Free()
	return false
end

---@param device rizu.AudioDeviceConfig
---@param device_id integer?
---@param backend rizu.AudioBackend
---@param selected string?
function AudioModel:load(device, device_id, backend, selected)
	if device.period == 0 then
		device.period = bass.default_dev_period
	end
	if device.buffer == 0 then
		device.buffer = bass.default_dev_buffer
	end
	self.backend = backend
	self.selected = ""
	self.device = device
	self.sdl_status = nil
	OutputConfig.set({backend = "bass_default", period = device.period, buffer = device.buffer})

	self.worker_only = false
	if OutputConfig.isSdl(backend) then
		local driver = ({sdl3_pipewire = "pipewire", sdl3_wasapi = "wasapi"})[backend]
		local status, err = sdl.init(getSdlSampleFrames(device.period), driver)
		self.sdl_status = status
		if not status then
			self.startup_warning = "SDL3 failed to initialize (" .. tostring(err) .. "). Using BASS default."
		end
	elseif OutputConfig.isBassWasapi(backend) and jit.os ~= "Windows" then
		self.startup_warning = "WASAPI is only available on Windows. Using BASS default."
	end

	if self.sdl_status or (OutputConfig.isBassWasapi(backend) and jit.os == "Windows") then
		-- A second BASS output can hold the endpoint open and prevent exclusive access.
		if bass.BASS_GetDevice() ~= 0 then bass.init(0) end
		if bass.BASS_GetDevice() == 0 then
			self.worker_only = true
			local buffer = backend == "wasapi_exclusive" and device.minimum_buffer and 0 or device.buffer
			OutputConfig.set({backend = backend, period = device.period, buffer = buffer})
			OutputConfig.get().device_id = self:restoreDevice(selected)
			return
		end
		self.sdl_status = nil
		self.startup_warning = "Could not initialize the audio decoder. Using BASS default."
	end

	bass.setDevicePeriod(device.period)
	bass.setDeviceBuffer(device.buffer)
	if backend == "pipewire_low_latency" then
		configurePipeWireLatency(device)
	end
	if OutputConfig.isSdl(backend) or OutputConfig.isBassWasapi(backend) then
		self.backend = "bass_default"
	else
		device_id = self:restoreDevice(selected) or device_id
	end
	if initStartedDevice(device_id) then
		return
	end
	self.sdl_status = nil
	OutputConfig.set({backend = "bass_default", period = device.period, buffer = device.buffer})
	self.selected = ""
	if device_id then
		self.startup_warning = "The selected audio device failed to initialize; using the default output device."
		print("AudioModel: " .. self.startup_warning)
		if initStartedDevice() then
			return
		end
	end
	self.startup_warning = "No audio output device is available; using the BASS no-sound device."
	print("AudioModel: " .. self.startup_warning)
	if bass.BASS_GetDevice() ~= 0 then bass.init(0) end
	assert(tonumber(bass.BASS_GetDevice()) >= 0, "Could not initialize the BASS no-sound device")
end

return AudioModel
