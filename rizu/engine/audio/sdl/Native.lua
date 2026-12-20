local ffi = require("ffi")
local C = require("sdl3.audio")

---@class rizu.audio.sdl.Stream
---@field handle ffi.cdata*
---@field device rizu.audio.OutputDevice

local Native = {}

local configured_sample_frames = 0

---@return string error
function Native.getError()
	local ptr = C.SDL_GetError()
	return ptr ~= nil and ffi.string(ptr) or "Unknown SDL error"
end

---@param sample_frames integer
---@param driver_name string?
---@return rizu.audio.OutputDevice? status
---@return string? error
function Native.init(sample_frames, driver_name)
	if driver_name == "pipewire" and jit.os ~= "Linux" then
		return nil, "SDL3 PipeWire is only available on Linux"
	end
	if driver_name == "wasapi" and jit.os ~= "Windows" then
		return nil, "SDL3 WASAPI is only available on Windows"
	end
	if C.SDL_WasInit(C.SDL_INIT_AUDIO) == 0 then
		if driver_name and not C.SDL_SetHint("SDL_AUDIO_DRIVER", driver_name) then
			return nil, Native.getError()
		end
		if not C.SDL_SetHint("SDL_AUDIO_DEVICE_SAMPLE_FRAMES", tostring(sample_frames)) then
			return nil, Native.getError()
		end
		if not C.SDL_InitSubSystem(C.SDL_INIT_AUDIO) then
			return nil, Native.getError()
		end
	end

	local driver_ptr = C.SDL_GetCurrentAudioDriver()
	local driver = driver_ptr ~= nil and ffi.string(driver_ptr) or ""
	if driver_name and driver ~= driver_name then
		return nil, "SDL initialized the " .. driver .. " audio driver instead of " .. driver_name
	end

	---@type {[0]: integer}
	local count = ffi.new("int[1]")
	local devices = C.SDL_GetAudioPlaybackDevices(count)
	local device_id = C.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK
	local device_name = "Default playback device"
	if devices ~= nil then
		if count[0] > 0 then
			device_id = devices[0]
			local name_ptr = C.SDL_GetAudioDeviceName(devices[0])
			if name_ptr ~= nil then
				device_name = ffi.string(name_ptr)
			end
		end
		C.SDL_free(devices)
	end

	---@type {[0]: sdl3.audio.AudioSpec}
	local spec = ffi.new("SDL_AudioSpec[1]")
	---@type {[0]: integer}
	local actual_frames = ffi.new("int[1]")
	if not C.SDL_GetAudioDeviceFormat(C.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, spec, actual_frames) then
		return nil, Native.getError()
	end

	local device_sample_frames = actual_frames[0]
	if device_sample_frames <= 0 then
		device_sample_frames = sample_frames
	end
	configured_sample_frames = device_sample_frames
	return {
		id = device_id,
		name = device_name,
		driver = driver,
		sample_rate = spec[0].freq,
		channels = spec[0].channels,
		sample_frames = device_sample_frames,
	}
end

---@param sample_rate integer
---@param channels integer
---@return rizu.audio.sdl.Stream
function Native.open(sample_rate, channels)
	---@type {[0]: sdl3.audio.AudioSpec}
	local spec = ffi.new("SDL_AudioSpec[1]")
	spec[0].format = C.SDL_AUDIO_F32LE
	spec[0].channels = channels
	spec[0].freq = sample_rate
	local handle = C.SDL_OpenAudioDeviceStream(C.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, spec, nil, nil)
	assert(handle ~= nil, Native.getError())

	---@type {[0]: sdl3.audio.AudioSpec}
	local device_spec = ffi.new("SDL_AudioSpec[1]")
	---@type {[0]: integer}
	local sample_frames = ffi.new("int[1]")
	local device_id = C.SDL_GetAudioStreamDevice(handle)
	if not C.SDL_GetAudioDeviceFormat(device_id, device_spec, sample_frames) then
		local message = Native.getError()
		C.SDL_DestroyAudioStream(handle)
		error(message)
	end
	local name_ptr = C.SDL_GetAudioDeviceName(device_id)
	local driver_ptr = C.SDL_GetCurrentAudioDriver()
	local device_sample_frames = sample_frames[0]
	if device_sample_frames <= 0 then
		device_sample_frames = configured_sample_frames
	end
	return {
		handle = handle,
		device = {
			id = device_id,
			name = name_ptr ~= nil and ffi.string(name_ptr) or "Default playback device",
			driver = driver_ptr ~= nil and ffi.string(driver_ptr) or "",
			sample_rate = device_spec[0].freq,
			channels = device_spec[0].channels,
			sample_frames = device_sample_frames,
		},
	}
end

---@param stream rizu.audio.sdl.Stream
---@return integer bytes
function Native.getQueued(stream)
	local bytes = C.SDL_GetAudioStreamQueued(stream.handle)
	assert(bytes >= 0, Native.getError())
	return bytes
end

---@param stream rizu.audio.sdl.Stream
---@param data ffi.cdata*
---@param bytes integer
function Native.put(stream, data, bytes)
	assert(C.SDL_PutAudioStreamData(stream.handle, data, bytes), Native.getError())
end

---@param stream rizu.audio.sdl.Stream
function Native.clear(stream)
	assert(C.SDL_ClearAudioStream(stream.handle), Native.getError())
end

---@param stream rizu.audio.sdl.Stream
function Native.play(stream)
	assert(C.SDL_ResumeAudioStreamDevice(stream.handle), Native.getError())
end

---@param stream rizu.audio.sdl.Stream
function Native.pause(stream)
	assert(C.SDL_PauseAudioStreamDevice(stream.handle), Native.getError())
end

---@param stream rizu.audio.sdl.Stream
function Native.close(stream)
	C.SDL_DestroyAudioStream(stream.handle)
end

return Native
