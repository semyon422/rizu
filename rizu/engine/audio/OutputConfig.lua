---@alias rizu.AudioBackend "bass_default"|"pipewire_low_latency"|"sdl3_pipewire"|"sdl3_default"|"sdl3_wasapi"|"wasapi_shared"|"wasapi_exclusive"

---@class rizu.audio.OutputConfigData
---@field backend rizu.AudioBackend
---@field period number
---@field buffer number

---@class rizu.audio.OutputDevice
---@field id integer
---@field name string
---@field driver string
---@field sample_rate integer
---@field channels integer
---@field sample_frames integer

---@class rizu.audio.OutputRuntimeStatus
---@field queued_ms number
---@field target_queue_ms number
---@field period_ms number
---@field underruns integer?
---@field device rizu.audio.OutputDevice

local OutputConfig = {}

---@param backend rizu.AudioBackend
---@return boolean
function OutputConfig.isSdl(backend)
	return backend == "sdl3_default" or backend == "sdl3_pipewire" or backend == "sdl3_wasapi"
end

---@param backend rizu.AudioBackend
---@return boolean
function OutputConfig.isBassWasapi(backend)
	return backend == "wasapi_shared" or backend == "wasapi_exclusive"
end

---@type rizu.audio.OutputConfigData
local current = {
	backend = "bass_default",
	period = 0,
	buffer = 0,
}

---@type rizu.audio.OutputRuntimeStatus?
local runtime_status

---@param config rizu.audio.OutputConfigData
function OutputConfig.set(config)
	current = {
		backend = config.backend,
		period = config.period,
		buffer = config.buffer,
	}
	runtime_status = nil
end

---@return rizu.audio.OutputConfigData
function OutputConfig.get()
	return current
end

---@param status rizu.audio.OutputRuntimeStatus?
function OutputConfig.setRuntimeStatus(status)
	runtime_status = status
end

---@return rizu.audio.OutputRuntimeStatus?
function OutputConfig.getRuntimeStatus()
	return runtime_status
end

return OutputConfig
