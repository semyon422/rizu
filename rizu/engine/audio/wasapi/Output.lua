local ffi = require("ffi")
local bit = require("bit")
local bass = require("bass")
local flags = require("bass.flags")
local wasapi = require("bass.wasapi")
local bass_assert = require("bass.assert")
local Master = require("rizu.engine.audio.bass.Master")
local OutputConfig = require("rizu.engine.audio.OutputConfig")

local DEFAULT_OUTPUT = wasapi.BASS_DEVICE_ENABLED + wasapi.BASS_DEVICE_DEFAULT
local EXCLUSIVE = wasapi.BASS_WASAPI_EXCLUSIVE

---@class rizu.engine.audio.wasapi.Output: rizu.engine.audio.bass.Master
---@operator call: rizu.engine.audio.wasapi.Output
local Output = Master + {}

---@param sources rizu.audio.ISource[]
---@param config rizu.audio.OutputConfigData
---@param api bass.wasapi.Api?
function Output:new(sources, config, api)
	api = api or wasapi.load()
	self.api = api
	local exclusive = config.backend == "wasapi_exclusive"
	local driver = exclusive and "WASAPI exclusive" or "WASAPI shared"
	local device = ffi.new("BASS_WASAPI_DEVICEINFO") --[[@as bass.wasapi.DeviceInfo]]
	local id = 0
	while true do
		if api.BASS_WASAPI_GetDeviceInfo(id, device) == 0 then
			error(driver .. " has no default playback device", 0)
		end
		if bit.band(device.flags, DEFAULT_OUTPUT + wasapi.BASS_DEVICE_INPUT) == DEFAULT_OUTPUT then break end
		id = id + 1
	end
	local name = ffi.string(device.name)
	local rate, channels = device.mixfreq, device.mixchans
	local init_flags = wasapi.BASS_WASAPI_EVENT
	local buffer, period = 0, 0.001
	if exclusive then
		channels = 2
		rate = 0
		for _, hz in ipairs({44100, 48000, device.mixfreq}) do
			if api.BASS_WASAPI_CheckFormat(id, hz, channels, EXCLUSIVE) ~= -1 then
				rate = hz
				break
			end
		end
		if rate == 0 then error("WASAPI exclusive requires a supported stereo format", 0) end
		init_flags = init_flags + EXCLUSIVE
		-- Exclusive event mode alternates two buffers.
		buffer, period = math.max(device.minperiod, config.buffer / 2000), 0
	elseif rate <= 0 or channels <= 0 then
		error("WASAPI shared requires a valid device mix format", 0)
	end
	-- WASAPIPROC_BASS uses the decoding mixer's format.
	Master.new(self, sources, true, rate, channels)
	self.frame_size = channels * ffi.sizeof("float")
	local proc = wasapi.WASAPIPROC_BASS
	local channel = ffi.cast("void *", ffi.cast("uint32_t", self.mixer_channel))
	if api.BASS_WASAPI_Init(id, exclusive and rate or 0, exclusive and channels or 0, init_flags, buffer, period, proc, channel) == 0 then
		---@type integer
		local code = bass.BASS_ErrorGetCode()
		self:release()
		if exclusive and code == wasapi.BASS_ERROR_BUSY then error(name .. " is busy. Close other audio apps to use WASAPI exclusive", 0) end
		if exclusive and code == wasapi.BASS_ERROR_WASAPI_DENIED then error("Windows denied exclusive access to " .. name, 0) end
		error(driver .. " could not open " .. name .. " (BASS error " .. code .. ")", 0)
	end
	self.open = true
	local info = ffi.new("BASS_WASAPI_INFO") --[[@as bass.wasapi.Info]]
	if api.BASS_WASAPI_GetInfo(info) == 0 or info.buflen <= 0 then
		self:release()
		error(driver .. " did not report a valid buffer size", 0)
	end
	local frames = math.floor(info.buflen / self.frame_size)
	local ms = frames / rate * 1000
	self.status = {
		device = {id = id, name = name, driver = driver, sample_rate = rate, channels = channels, sample_frames = frames},
		-- Shared mode reports the buffer size without the negotiated event period.
		period_ms = exclusive and ms or 0, target_queue_ms = ms, queued_ms = 0,
	}
end

function Output:play()
	if self.api.BASS_WASAPI_Start() == 0 then error(self.status.device.driver .. " failed to start", 0) end
	self:update()
end

function Output:clear()
	bass_assert(self.api.BASS_WASAPI_Stop(1) ~= 0)
	self:play()
end

---@param muted boolean
function Output:setMuted(muted)
	bass_assert(bass.BASS_ChannelSetAttribute(self.mixer_channel, flags.BASS_ATTRIB_VOLDSP, muted and 0 or 1) ~= 0)
end

function Output:update()
	local bytes = self.api.BASS_WASAPI_GetData(nil, flags.BASS_DATA_AVAILABLE)
	if bytes < 0 or self.api.BASS_WASAPI_IsStarted() == 0 then
		error(self.status.device.driver .. " playback stopped", 0)
	end
	self.status.queued_ms = bytes / self.frame_size / self.sample_rate * 1000
	OutputConfig.setRuntimeStatus(self.status)
end

---@param decoded_position number
---@param rate number?
---@return number
function Output:getPosition(decoded_position, rate)
	return decoded_position - self.status.queued_ms / 1000 * (rate or 1)
end

function Output:release()
	if self.open then
		self.api.BASS_WASAPI_Free()
		self.open = false
	end
	Master.release(self)
end

return Output
