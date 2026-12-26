local IMixerSource = require("rizu.engine.audio.IMixerSource")
local ffi = require("ffi")
local Decoder = require("rizu.engine.audio.bass.Decoder")
local bass = require("bass")
local bass_mix = require("bass.mix")
local bass_fx = require("bass.fx")
local bass_flags = require("bass.flags")
local bass_assert = require("bass.assert")

local SECONDS_PER_USE = 2
local MAX_IDLE = 64

---@class rizu.engine.audio.bass.MixerSource.Sample
---@field handle integer
---@field frames integer
---@field idle integer[]

---@class rizu.engine.audio.bass.MixerSource.Voice
---@field channel integer
---@field decoder rizu.audio.bass.Decoder?
---@field sample rizu.engine.audio.bass.MixerSource.Sample?
---@field name string?

---@class rizu.audio.bass.MixerSource: rizu.engine.audio.IMixerSource
---@operator call: rizu.audio.bass.MixerSource
local MixerSource = IMixerSource + {}

---@param use_tempo boolean?
---@param sample_format rizu.audio.SampleFormat?
---@param decode_output boolean?
function MixerSource:new(use_tempo, sample_format, decode_output)
	self.use_tempo = use_tempo
	self.decode_output = decode_output == true
	self.sample_rate = 44100
	self.sample_format = sample_format or "int16"
	assert(self.sample_format == "int16" or self.sample_format == "float32")

	local flags = bass_flags.BASS_MIXER_NONSTOP
	if self.sample_format == "float32" then
		flags = flags + bass_flags.BASS_SAMPLE_FLOAT
	end
	if use_tempo or self.decode_output then
		flags = flags + bass_flags.BASS_STREAM_DECODE
	end

	---@type integer
	self.mixer_channel = bass_mix.BASS_Mixer_StreamCreate(self.sample_rate, 2, flags)
	bass_assert(self.mixer_channel ~= 0)

	if use_tempo then
		local tempo_flags = bass_flags.BASS_FX_FREESOURCE
		if self.decode_output then
			tempo_flags = tempo_flags + bass_flags.BASS_STREAM_DECODE
		end
		self.channel = bass_fx.BASS_FX_TempoCreate(self.mixer_channel, tempo_flags)
		bass_assert(self.channel ~= 0)
	else
		self.channel = self.mixer_channel
	end

	-- Reduce playback buffer to minimum for lowest latency
	bass.BASS_ChannelSetAttribute(self.channel, bass_flags.BASS_ATTRIB_BUFFER, 0)

	if not self.decode_output then
		bass.BASS_ChannelPlay(self.channel, false)
	end

	self.cache_limit = 32 * 1024 * 1024
	self.cache_bytes = 0
	self.idle_count = 0
	self.samples = {} ---@type {[string]: rizu.engine.audio.bass.MixerSource.Sample|false}
	---@type rizu.engine.audio.bass.MixerSource.Voice[]
	self.active_sounds = {}

	self.gc_proxy = newproxy(true)
	local mt = getmetatable(self.gc_proxy)
	function mt.__gc()
		if not self.released then
			self:release()
		end
	end
end

function MixerSource:release()
	if self.released then
		return
	end
	self.released = true

	bass_assert(bass.BASS_ChannelFree(self.channel) == 1)

	for _, voice in ipairs(self.active_sounds) do
		if voice.decoder then voice.decoder:release() end
	end
	-- BASS frees every channel derived from a sample, including idle voices.
	for _, sample in pairs(self.samples) do
		if sample then bass_assert(bass.BASS_SampleFree(sample.handle) == 1) end
	end
	self.samples, self.active_sounds = {}, {}
	self.cache_bytes, self.idle_count = 0, 0
end

---@param data string
---@param uses integer?
function MixerSource:prepare(data, uses)
	if self.samples[data] ~= nil or self.cache_bytes >= self.cache_limit then return end
	self.samples[data] = false
	local decoder = Decoder(data, self.sample_format)
	local frames = decoder:getFrameDuration()
	local bytes = frames * decoder:getChannelCount() * decoder:getBytesPerSample()
	local max_seconds = math.min(SECONDS_PER_USE * (uses or 1), 8)
	if frames == 0 or frames > max_seconds * self.sample_rate or self.cache_bytes + bytes > self.cache_limit then
		decoder:release()
		return
	end

	local pcm = ffi.new("uint8_t[?]", bytes)
	local ok, read = pcall(decoder.getFrames, decoder, pcm, frames)
	decoder:release()
	if not ok or read ~= frames then return end
	local flags = self.sample_format == "float32" and bass_flags.BASS_SAMPLE_FLOAT or 0
	---@type integer
	local handle = bass.BASS_SampleCreate(bytes, self.sample_rate, 2, 1, flags)
	if handle == 0 then return end
	if bass.BASS_SampleSetData(handle, pcm) == 0 then
		bass.BASS_SampleFree(handle)
		return
	end
	self.samples[data] = {handle = handle, frames = frames, idle = {}}
	self.cache_bytes = self.cache_bytes + bytes
end

---@private
---@param index integer
function MixerSource:finish(index)
	local voice = table.remove(self.active_sounds, index)
	if voice.decoder then
		voice.decoder:release()
	elseif voice.sample and self.idle_count < MAX_IDLE then
		bass_assert(bass_mix.BASS_Mixer_ChannelRemove(voice.channel) == 1)
		table.insert(voice.sample.idle, voice.channel)
		self.idle_count = self.idle_count + 1
	else
		bass_assert(bass.BASS_ChannelFree(voice.channel) == 1)
	end
end

---@param data string
---@param volume number?
---@param offset number?
---@param name string? Restart a matching UI sound.
---@param rate number?
function MixerSource:playSample(data, volume, offset, name, rate)
	if name then
		for i, voice in ipairs(self.active_sounds) do
			if voice.name == name then
				self:finish(i)
				break
			end
		end
	end
	self:prepare(data)
	local sample = self.samples[data]
	local frame = math.floor(math.max(0, offset or 0) * self.sample_rate)
	---@type integer
	local channel
	---@type rizu.audio.bass.Decoder?
	local decoder
	if sample then
		if frame >= sample.frames then return end
		channel = table.remove(sample.idle)
		if channel then
			self.idle_count = self.idle_count - 1
		else
			local flags = bass_flags.BASS_SAMCHAN_STREAM + bass_flags.BASS_STREAM_DECODE
			channel = bass.BASS_SampleGetChannel(sample.handle, flags) --[[@as integer]]
			bass_assert(channel ~= 0)
		end
		local bytes = frame * 2 * (self.sample_format == "float32" and 4 or 2)
		bass_assert(bass.BASS_ChannelSetPosition(channel, bytes, bass_flags.BASS_POS_BYTE) == 1)
	else
		decoder = Decoder(data, self.sample_format)
		if frame >= decoder:getFrameDuration() then
			decoder:release()
			return
		end
		if frame > 0 then decoder:setFramePosition(frame) end
		channel = decoder.resample_channel
	end
	bass_assert(bass.BASS_ChannelSetAttribute(channel, bass_flags.BASS_ATTRIB_VOL, volume or 1) == 1)
	-- Reused channels must reset their frequency, without adding pitch calls to ordinary hitsounds.
	if rate or self.variable_pitch then
		self.variable_pitch = true
		bass_assert(bass.BASS_ChannelSetAttribute(channel, bass_flags.BASS_ATTRIB_FREQ, self.sample_rate * (rate or 1)) == 1)
	end
	bass_assert(bass_mix.BASS_Mixer_StreamAddChannel(self.mixer_channel, channel, bass_flags.BASS_MIXER_NORAMPIN) == 1)
	table.insert(self.active_sounds, {channel = channel, sample = sample or nil, decoder = decoder, name = name})
end

function MixerSource:update()
	for i = #self.active_sounds, 1, -1 do
		local voice = self.active_sounds[i]
		local channel = voice.channel
		local stopped = bass_mix.BASS_Mixer_ChannelIsActive(channel) == 0
		-- A resampling mixer can stall at EOF instead of reporting stopped.
		if voice.decoder and not stopped then
			---@type integer
			local length = bass.BASS_ChannelGetLength(channel, bass_flags.BASS_POS_BYTE)
			stopped = length > 0 and bass_mix.BASS_Mixer_ChannelGetPosition(channel, bass_flags.BASS_POS_BYTE) >= length
		end
		if stopped then
			self:finish(i)
		end
	end
end

function MixerSource:play()
	if not self.decode_output then
		bass.BASS_ChannelPlay(self.channel, false)
	end
end

function MixerSource:pause()
	if not self.decode_output then
		bass.BASS_ChannelPause(self.channel)
	end
end

---@param rate number
function MixerSource:setRate(rate)
	if self.use_tempo then
		bass_assert(bass.BASS_ChannelSetAttribute(self.channel, bass_flags.BASS_ATTRIB_TEMPO, (rate - 1) * 100) == 1)
	else
		bass.BASS_ChannelSetAttribute(self.channel, bass_flags.BASS_ATTRIB_FREQ, self.sample_rate * rate)
	end
end

---@param volume number
function MixerSource:setVolume(volume)
	bass.BASS_ChannelSetAttribute(self.channel, bass_flags.BASS_ATTRIB_VOL, volume)
end

return MixerSource
