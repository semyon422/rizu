local ffi = require("ffi")
local bit = require("bit")
local bass = require("bass")
local flags = require("bass.flags")
local wasapi = require("bass.wasapi")
local bass_assert = require("bass.assert")
local Master = require("rizu.engine.audio.bass.Master")
local OutputConfig = require("rizu.engine.audio.OutputConfig")

local BYTES_PER_FRAME = 8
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
	local device = ffi.new("BASS_WASAPI_DEVICEINFO") --[[@as bass.wasapi.DeviceInfo]]
	local id = 0
	while true do
		if api.BASS_WASAPI_GetDeviceInfo(id, device) == 0 then
			error("WASAPI exclusive has no default playback device", 0)
		end
		if bit.band(device.flags, DEFAULT_OUTPUT + wasapi.BASS_DEVICE_INPUT) == DEFAULT_OUTPUT then break end
		id = id + 1
	end
	local name = ffi.string(device.name)
	local rate ---@type integer?
	for _, hz in ipairs({44100, 48000, device.mixfreq}) do
		if api.BASS_WASAPI_CheckFormat(id, hz, 2, EXCLUSIVE) ~= -1 then
			rate = hz
			break
		end
	end
	if not rate then error("WASAPI exclusive requires a supported stereo format", 0) end
	Master.new(self, sources, true, rate)

	-- Event mode alternates two buffers. WASAPIPROC_BASS pulls the mixer entirely in native code.
	local period = math.max(device.minperiod, config.buffer / 2000)
	local proc = wasapi.WASAPIPROC_BASS
	local channel = ffi.cast("void *", ffi.cast("uint32_t", self.mixer_channel))
	if api.BASS_WASAPI_Init(id, rate, 2, EXCLUSIVE + wasapi.BASS_WASAPI_EVENT, period, 0, proc, channel) == 0 then
		---@type integer
		local code = bass.BASS_ErrorGetCode()
		self:release()
		if code == wasapi.BASS_ERROR_BUSY then error(name .. " is busy. Close other audio apps to use WASAPI exclusive", 0) end
		if code == wasapi.BASS_ERROR_WASAPI_DENIED then error("Windows denied exclusive access to " .. name, 0) end
		error("WASAPI exclusive could not open " .. name .. " (BASS error " .. code .. ")", 0)
	end
	self.open = true
	local info = ffi.new("BASS_WASAPI_INFO") --[[@as bass.wasapi.Info]]
	if api.BASS_WASAPI_GetInfo(info) == 0 or info.buflen <= 0 then
		self:release()
		error("WASAPI exclusive did not report a valid buffer size", 0)
	end
	local frames = math.floor(info.buflen / BYTES_PER_FRAME)
	local ms = frames / rate * 1000
	self.status = {
		device = {id = id, name = name, driver = "WASAPI exclusive", sample_rate = rate, channels = 2, sample_frames = frames},
		period_ms = ms, target_queue_ms = ms, queued_ms = 0,
	}
end

function Output:play()
	if self.api.BASS_WASAPI_Start() == 0 then error("WASAPI exclusive failed to start", 0) end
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
		error("WASAPI exclusive playback stopped", 0)
	end
	self.status.queued_ms = bytes / BYTES_PER_FRAME / self.sample_rate * 1000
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
