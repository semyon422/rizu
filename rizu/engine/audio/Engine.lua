local class = require("class")
local table_util = require("table_util")
local ffi = require("ffi")
local Wave = require("audio.Wave")
local ChartAudio = require("rizu.engine.audio.ChartAudio")
local IOutput = require("rizu.engine.audio.IOutput")
local IMixerSource = require("rizu.engine.audio.IMixerSource")
local ISource = require("rizu.engine.audio.ISource")
local OutputConfig = require("rizu.engine.audio.OutputConfig")
local SoftwareMixer = require("rizu.engine.audio.SoftwareMixer")
local FakeProvider = require("rizu.engine.audio.fake.Provider")

---@class rizu.audio.Engine
---@operator call: rizu.audio.Engine
---@field source rizu.audio.ISource
---@field foregroundSource rizu.engine.audio.IMixerSource
---@field provider rizu.audio.IProvider
---@field output rizu.audio.IOutput
local Engine = class()

Engine.music_volume = 1
Engine.keysounds_volume = 1

function Engine:new()
	self.mode = {primary = "bass_sample", secondary = "bass_sample"}
	self.source = ISource()
	self.foregroundSource = IMixerSource()
	self.output = IOutput()
	self.provider = FakeProvider()
	self.offset = 0
end

---@param mode {primary: string, secondary: string}
function Engine:setAudioMode(mode)
	self.mode = mode
end

---@param enabled boolean
function Engine:setEnabled(enabled)
	if enabled then
		local BassProvider = require("rizu.engine.audio.bass.Provider")
		self.provider = BassProvider(OutputConfig.isSdl(OutputConfig.get().backend))
	else
		self.provider = FakeProvider()
	end
end

---@param chart chart.Chart
---@param resources {[string]: string}?
---@param auto_key_sound boolean?
---@param checkpoint (fun())?
function Engine:load(chart, resources, auto_key_sound, checkpoint)
	local chart_audio = ChartAudio()
	chart_audio:load(chart, auto_key_sound, checkpoint)
	if checkpoint then checkpoint() end
	self:loadPrepared(chart_audio, resources or {}, checkpoint)
end

---@param chart_audio rizu.ChartAudio
---@param resources {[string]: string}
---@param checkpoint (fun())?
function Engine:loadPrepared(chart_audio, resources, checkpoint)
	self.chart_audio = chart_audio
	self.resources = resources

	local use_tempo_secondary = self.mode.secondary == "bass_fx_tempo"
	self.foregroundSource = self.provider:createMixerSource(use_tempo_secondary, "float32")
	self.foregroundSource:setVolume(self.keysounds_volume)
	local counts = chart_audio.keysounds
	local names = table_util.keys(counts)
	table.sort(names, function(a, b)
		if counts[a] == counts[b] then return a < b end
		return counts[a] > counts[b]
	end)
	for _, name in ipairs(names) do
		local data = resources[name]
		if data then self.foregroundSource:prepare(data, counts[name]) end
		if checkpoint then checkpoint() end
	end

	-- The mixer owns each decoder before a yield, so unload can release partial loads.
	self.mixer = SoftwareMixer({}, {}, "float32")
	if not self.mixer:premix(chart_audio.sounds, resources, self.provider, checkpoint) then
		for _, sound in ipairs(chart_audio.sounds) do
			local data = self.resources[sound.name]
			if data then
				self.mixer:addSound(sound, self.provider:createDecoder(data))
				if checkpoint then checkpoint() end
			end
		end
	end
	self.mixer:setFramePosition(self.mixer.start_frame)
	if not self.mixer.empty then
		local use_tempo = self.mode.primary == "bass_fx_tempo"
		self.source = self.provider:createChartSource(self.mixer, use_tempo)
		self.source:setVolume(self.music_volume)
	end
	self.output = self.provider:createOutput({self.source, self.foregroundSource})
end

---@param name string
---@param volume number?
---@param offset number?
function Engine:playSample(name, volume, offset)
	if not self.resources then
		return
	end
	local data = self.resources[name]
	if not data then
		return
	end

	self.foregroundSource:playSample(data, volume, offset)
end

function Engine:unload()
	if self.output then
		self.output:release()
		self.output = IOutput()
	end

	if self.source then
		self.source:release()
		self.source = ISource()
	end

	if self.mixer then
		self.mixer:release()
		self.mixer = nil
	end

	if self.foregroundSource then
		self.foregroundSource:release()
		self.foregroundSource = IMixerSource()
	end

	self.chart_audio = nil
	self.resources = nil
	self.offset = 0
end

---@return number
function Engine:getStartTime()
	local chart_audio = self.chart_audio
	if not chart_audio then
		return 0
	end
	return chart_audio:getStartTime() - self.offset
end

---@return audio.Wave
function Engine:renderWave()
	local mixer = self.mixer
	if not mixer or mixer.empty then
		return Wave()
	end
	local position = mixer:getPosition()
	local start_time = mixer:getTimeBounds()
	local samples_duration = mixer:getSamplesDuration()
	if samples_duration <= 0 then
		return Wave()
	end
	mixer:setPosition(start_time)

	local wave = Wave()
	wave:initBuffer(mixer:getChannelCount(), samples_duration)
	local sample_format = mixer:getSampleFormat()
	if sample_format == "int16" then
		mixer:getFrames(wave.byte_ptr, samples_duration)
	else
		assert(sample_format == "float32", "Unsupported mixer sample format")
		local samples_count = samples_duration * mixer:getChannelCount()
		---@type {[integer]: number}
		local float_buf = ffi.new("float[?]", samples_count)
		mixer:getFrames(float_buf, samples_duration)
		for i = 0, samples_count - 1 do
			local sample = float_buf[i] * 32768
			wave.data_buf[i] = math.min(math.max(sample, -32768), 32767)
		end
	end
	mixer:setPosition(position)
	return wave
end

---@param mixed boolean?
---@return number?
function Engine:getPosition(mixed)
	return self.output:getPosition(self.source:getPosition(mixed)) - self.offset
end

---@param offset number
function Engine:setOffset(offset)
	if self.offset == offset then
		return
	end
	-- Seek relative to the decoded source, not the latency-adjusted audible
	-- position. Keep queued output intact so its latency is not counted twice.
	local position = self.source:getPosition() + offset - self.offset
	self.source:setPosition(position)
	self.offset = offset
end

function Engine:update()
	self.source:update()
	self.foregroundSource:update()
	self.output:update()
end

function Engine:play()
	self.source:play()
	self.foregroundSource:play()
	self.output:play()
end

function Engine:pause()
	self.output:pause()
	self.source:pause()
	self.foregroundSource:pause()
end

---@param rate number
function Engine:setRate(rate)
	self.source:setRate(rate)
	self.foregroundSource:setRate(rate)
end

---@param music_volume number
---@param keysounds_volume number
function Engine:setVolume(music_volume, keysounds_volume)
	self.music_volume = music_volume
	self.keysounds_volume = keysounds_volume
	self.source:setVolume(music_volume)
	self.foregroundSource:setVolume(keysounds_volume)
end

---@param position number
function Engine:setPosition(position)
	self.source:setPosition(position + self.offset)
	self.output:clear()
	self.output:update()
	-- Hitsounds usually don't seek with the song position,
	-- but we can reset the foreground mixer if needed.
	-- Currently we just let it be.
end

return Engine
