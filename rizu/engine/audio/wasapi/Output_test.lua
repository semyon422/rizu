local ffi = require("ffi")
local bass = require("bass")
local Output = require("rizu.engine.audio.wasapi.Output")
local OutputConfig = require("rizu.engine.audio.OutputConfig")
local AudioModel = require("rizu.app.AudioModel")

local test = {}

---@param t testing.T
function test.wasapi_device(t)
	assert(bass.initNoSound())
	local previous = OutputConfig.get()
	local started, freed = false, 0
	local init_result = 1
	local device_name = "Динамики 東京 (WASAPI)"
	---@type ffi.cdata*
	local name = ffi.new("char[?]", #device_name + 1, device_name)
	---@type bass.wasapi.Api
	local api = {
		BASS_WASAPI_GetDeviceInfo = function(id, device)
			if id > 1 then return 0 end
			device.name = name
			device.flags = id == 0 and 19 or 3 -- Default input comes first.
			device.mixfreq = 48000
			device.mixchans = 6
			device.minperiod = 0.005
			return 1
		end,
		BASS_WASAPI_CheckFormat = function(_, rate) return rate == 48000 and 0 or -1 end,
		BASS_WASAPI_Init = function(id, rate, channels, flags, buffer, period, proc, channel)
			t:eq(id, 1)
			t:eq(rate, 48000)
			t:eq(channels, 2)
			t:eq(flags, 17)
			t:eq(period, 0)
			t:aeq(buffer, 0.005, 1e-6)
			t:assert(proc == ffi.cast("void *", -1))
			t:assert(channel ~= nil)
			return init_result
		end,
		BASS_WASAPI_GetInfo = function(info) info.buflen = 240 * 8 return 1 end,
		BASS_WASAPI_Start = function() started = true return 1 end,
		BASS_WASAPI_Stop = function(reset) t:eq(reset, 1) started = false return 1 end,
		BASS_WASAPI_IsStarted = function() return started and 1 or 0 end,
		BASS_WASAPI_GetData = function() return 384 * 8 end,
		BASS_WASAPI_Free = function() freed = freed + 1 return 1 end,
	}
	OutputConfig.set({backend = "wasapi_exclusive", period = 2, buffer = 5})
	local out = Output({}, OutputConfig.get(), api)
	out:play()
	out:setMuted(true)
	out:clear()
	out:setMuted(false)
	local status = AudioModel():getStatus()
	t:eq(status.device_name, device_name)
	t:eq(status.transport, "BASSWASAPI")
	t:eq(status.latency, 10)
	t:eq(status.queued_ms, 8)
	t:aeq(out:getPosition(1, 1.5), 0.988, 1e-6)
	started = false
	t:has_error(function() out:update() end)
	out:release()
	out:release()
	t:eq(freed, 1)
	init_result = 0
	local ok, err = pcall(function() Output({}, OutputConfig.get(), api) end)
	t:eq(ok, false)
	t:assert(tostring(err):find(device_name, 1, true) ~= nil)
	t:eq(freed, 1)
	api.BASS_WASAPI_Init = function(id, rate, channels, flags, buffer, period, proc, channel)
		t:eq(id, 1)
		t:eq(rate, 0)
		t:eq(channels, 0)
		t:eq(flags, 16)
		t:eq(buffer, 0)
		t:aeq(period, 0.001, 1e-6)
		t:assert(proc == ffi.cast("void *", -1))
		t:assert(channel ~= nil)
		return 1
	end
	api.BASS_WASAPI_GetInfo = function(info) info.buflen = 240 * 24 return 1 end
	api.BASS_WASAPI_GetData = function() return 96 * 24 end
	OutputConfig.set({backend = "wasapi_shared", device_id = 1, period = 5, buffer = 20})
	out = Output({}, OutputConfig.get(), api)
	out:play()
	t:eq(out.channels, 6)
	t:eq(out.sample_rate, 48000)
	status = AudioModel():getStatus()
	t:eq(status.transport, "BASSWASAPI")
	t:eq(status.device_driver, "WASAPI shared")
	t:eq(status.period, 0)
	t:eq(status.buffer, 5)
	t:eq(status.latency, 5)
	t:eq(status.queued_ms, 2)
	out:release()
	t:eq(freed, 2)
	OutputConfig.set(previous)
end

return test
