local class = require("class")
local ffi = require("ffi")
local bass = require("bass")
local mix = require("bass.mix")
local bass_fft = require("bass.fft")

local fft_flags = {
	[256] = bass_fft.BASS_DATA_FFT256,
	[512] = bass_fft.BASS_DATA_FFT512,
	[1024] = bass_fft.BASS_DATA_FFT1024,
	[2048] = bass_fft.BASS_DATA_FFT2048,
	[4096] = bass_fft.BASS_DATA_FFT4096,
	[8192] = bass_fft.BASS_DATA_FFT8192,
	[16384] = bass_fft.BASS_DATA_FFT16384,
	[32768] = bass_fft.BASS_DATA_FFT32768,
}

---@class rizu.engine.audio.bass.FFT
---@operator call: rizu.engine.audio.bass.FFT
local FFT = class()

---@param size integer
function FFT:new(size)
	self.flag = assert(fft_flags[size], "Invalid FFT size: " .. tostring(size))
	self.buffer = ffi.new("float[?]", size / 2)
end

---@param channel integer
---@param buffered boolean
---@return ffi.cdata*?
function FFT:read(channel, buffered)
	-- Reading a decode channel directly would consume the next audio frames.
	local getData = buffered and mix.BASS_Mixer_ChannelGetData or bass.BASS_ChannelGetData
	if getData(channel, self.buffer, self.flag) > 0 then
		return self.buffer
	end
end

return FFT
