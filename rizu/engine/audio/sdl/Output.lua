local ffi = require("ffi")
local bass = require("bass")
local bass_assert = require("bass.assert")
local Master = require("rizu.engine.audio.bass.Master")
local Native = require("rizu.engine.audio.sdl.Native")
local OutputConfig = require("rizu.engine.audio.OutputConfig")

---@class rizu.audio.sdl.Output: rizu.engine.audio.bass.Master
---@operator call: rizu.audio.sdl.Output
local Output = Master + {}

---@param sample_rate integer
---@param device rizu.audio.OutputDevice
---@param buffer_ms number
---@return number period_seconds
---@return integer target_frames
function Output.getQueueTiming(sample_rate, device, buffer_ms)
	local period = device.sample_frames / device.sample_rate
	local target = math.floor((buffer_ms / 1000 - period) * sample_rate + 0.5)
	return period, math.max(math.ceil(period * sample_rate), target)
end

---@param sources rizu.audio.ISource[]
---@param config rizu.audio.OutputConfigData
function Output:new(sources, config)
	Master.new(self, sources, true)
	self.frame_size = self.channels * ffi.sizeof("float")
	self.stream = Native.open(self.sample_rate, self.channels)

	self.period, self.target_frames = Output.getQueueTiming(self.sample_rate, self.stream.device, config.buffer)
	self.target_bytes = self.target_frames * self.frame_size
	self.buffer = ffi.new("uint8_t[?]", self.target_bytes)
	self.playing = false
	self.started = false
	self.was_empty = true
	self.underruns = 0
	self:updateRuntimeStatus(0)
end

---@private
---@param queued_bytes integer
function Output:updateRuntimeStatus(queued_bytes)
	OutputConfig.setRuntimeStatus({
		queued_ms = queued_bytes / self.frame_size / self.sample_rate * 1000,
		target_queue_ms = self.target_frames / self.sample_rate * 1000,
		period_ms = self.period * 1000,
		underruns = self.underruns,
		device = self.stream.device,
	})
end

function Output:release()
	if self.released then
		return
	end
	if self.stream then
		self:updateRuntimeStatus(0)
		Native.close(self.stream)
	end
	Master.release(self)
end

---@param muted boolean
function Output:setMuted(muted)
	self.muted = muted
end

function Output:play()
	if self.playing then
		return
	end
	self.playing = true
	self:update()
	Native.play(self.stream)
	self.started = true
end

function Output:pause()
	if not self.playing then
		return
	end
	self.playing = false
	Native.pause(self.stream)
end

function Output:clear()
	Native.clear(self.stream)
	self.was_empty = true
	self:updateRuntimeStatus(0)
end

function Output:update()
	if not self.playing then
		return
	end
	local queued = Native.getQueued(self.stream)
	local empty = queued == 0
	if self.started and empty and not self.was_empty then
		self.underruns = self.underruns + 1
	end
	self.was_empty = empty

	local need_bytes = self.target_bytes - queued
	need_bytes = math.floor(need_bytes / self.frame_size) * self.frame_size
	if need_bytes > 0 then
		---@type integer
		local decoded = bass.BASS_ChannelGetData(self.mixer_channel, self.buffer, need_bytes)
		bass_assert(decoded >= 0 and decoded ~= 0xFFFFFFFF)
		if decoded > 0 then
			if self.muted then ffi.fill(self.buffer, decoded) end
			Native.put(self.stream, self.buffer, decoded)
			queued = queued + decoded
			self.was_empty = false
		end
	end
	self:updateRuntimeStatus(queued)
end

---@param decoded_position number
---@param rate number?
---@return number audible_position
function Output:getPosition(decoded_position, rate)
	local queued_frames = Native.getQueued(self.stream) / self.frame_size
	return decoded_position - (queued_frames / self.sample_rate + self.period) * (rate or 1)
end

return Output
