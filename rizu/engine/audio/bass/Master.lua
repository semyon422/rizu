local bass = require("bass")
local bass_assert = require("bass.assert")
local bass_flags = require("bass.flags")
local bass_mix = require("bass.mix")
local IOutput = require("rizu.engine.audio.IOutput")

---@class rizu.engine.audio.bass.Master.Source
---@field channel integer

---@class rizu.engine.audio.bass.Master: rizu.audio.IOutput
---@operator call: rizu.engine.audio.bass.Master
local Master = IOutput + {}

---@param sources rizu.audio.ISource[]
---@param decode boolean?
---@param sample_rate integer?
---@param channels integer?
function Master:new(sources, decode, sample_rate, channels)
	self.sample_rate = sample_rate or 44100
	self.channels = channels or 2
	local flags = bass_flags.BASS_SAMPLE_FLOAT + bass_flags.BASS_MIXER_NONSTOP
	-- Buffer the combined mix for non-consuming FFT reads on every output backend.
	self.mix_channel = bass_mix.BASS_Mixer_StreamCreate(self.sample_rate, self.channels, flags + bass_flags.BASS_STREAM_DECODE)
	bass_assert(self.mix_channel ~= 0)
	if decode then flags = flags + bass_flags.BASS_STREAM_DECODE end
	self.mixer_channel = bass_mix.BASS_Mixer_StreamCreate(self.sample_rate, self.channels, flags)
	bass_assert(self.mixer_channel ~= 0)
	bass_assert(bass_mix.BASS_Mixer_StreamAddChannel(self.mixer_channel, self.mix_channel,
		bass_flags.BASS_MIXER_NORAMPIN + bass_flags.BASS_MIXER_CHAN_BUFFER) == 1)
	self.gc_proxy = newproxy(true)
	local mt = getmetatable(self.gc_proxy)
	function mt.__gc()
		if not self.released then
			self:release()
		end
	end
	if not decode then
		bass_assert(bass.BASS_ChannelSetAttribute(self.mixer_channel, bass_flags.BASS_ATTRIB_BUFFER, 0) == 1)
	end
	for _, source in ipairs(sources) do
		self:attach(source, true)
	end
end

---@param source rizu.audio.ISource
---@param enabled boolean
function Master:attach(source, enabled)
	local channel = (source --[[@as rizu.engine.audio.bass.Master.Source]]).channel
	if not channel then return end
	if enabled then
		bass_assert(bass_mix.BASS_Mixer_StreamAddChannel(self.mix_channel, channel, bass_flags.BASS_MIXER_NORAMPIN) == 1)
	else
		bass_assert(bass_mix.BASS_Mixer_ChannelRemove(channel) == 1)
	end
end

function Master:play()
	bass_assert(bass.BASS_ChannelPlay(self.mixer_channel, false) == 1)
end

---@param muted boolean
function Master:setMuted(muted)
	bass_assert(bass.BASS_ChannelSetAttribute(self.mixer_channel, bass_flags.BASS_ATTRIB_VOL, muted and 0 or 1) == 1)
end

function Master:release()
	if self.released then return end
	self.released = true
	bass_assert(bass.BASS_ChannelFree(self.mixer_channel) == 1)
	bass_assert(bass.BASS_ChannelFree(self.mix_channel) == 1)
end

return Master
