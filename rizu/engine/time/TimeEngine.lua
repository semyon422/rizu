local class = require("class")
local TimeAdjust = require("rizu.engine.time.TimeAdjust")
local LocalTimer = require("rizu.engine.time.LocalTimer")
local VisualEnhancer = require("rizu.engine.time.VisualEnhancer")

---@class rizu.TimeEngine
---@operator call: rizu.TimeEngine
local TimeEngine = class()

TimeEngine.const = false
TimeEngine.playback_rate_valid = true
TimeEngine.playback_discrepancies = 0

function TimeEngine:new()
	self.adjust = TimeAdjust()
	self.enhancer = VisualEnhancer()
	self.timer = LocalTimer()
	self:updateTime()
end

---@param global_time number
---@param skip_audio_sync boolean?
function TimeEngine:setGlobalTime(global_time, skip_audio_sync)
	local previous = self.timer:getGlobalTime()
	self.timer:setGlobalTime(global_time)
	-- Live audio position belongs to the frame, not an earlier key event.
	if not skip_audio_sync then self:adjustTime() end
	self:updateTime()

	if self.timer.is_playing and self.playback_rate_valid and previous then
		self:checkPlaybackRate(global_time - previous)
	end
end

---@param time number
function TimeEngine:setTime(time)
	self.expected_time = nil
	self.timer:setTime(time, true)
	self:updateTime()
end

---@param rate number
function TimeEngine:setRate(rate)
	self.timer:setRate(rate)
end

---@param adjust_factor number
function TimeEngine:setAdjustFactor(adjust_factor)
	self.adjust:setFactor(adjust_factor)
end

---@param adjust_time fun(): number?
function TimeEngine:setAdjustFunction(adjust_time)
	self.adjust_time = adjust_time
end

---@return number
function TimeEngine:getOffsync()
	local adjust_time = self.adjust_time and self.adjust_time()
	if not adjust_time then
		return 0
	end

	return self.time - adjust_time
end

---@private
function TimeEngine:adjustTime()
	if not self.timer.is_playing then
		return
	end

	local adjust_time = self.adjust_time and self.adjust_time()
	if not adjust_time then
		return
	end

	local adjusted_time = self.adjust:adjust(self.timer:getTime(true), adjust_time)
	if not adjusted_time then
		return
	end

	self.timer:setTime(adjusted_time)
end

---@private
---@param elapsed number
function TimeEngine:checkPlaybackRate(elapsed)
	if not self.expected_time then
		self.expected_time = self.time
		return
	end

	self.expected_time = self.expected_time + elapsed * self.timer.rate
	if math.abs(self.time - self.expected_time) > 0.3 then
		self.expected_time = nil
		self.playback_discrepancies = self.playback_discrepancies + 1
		self.playback_rate_valid = self.playback_discrepancies < 7
	end
end

---@private
function TimeEngine:updateTime()
	self.time = self.timer:getTime()
	self.time_no_mono = self.timer:getTime(true)

	local enh_time = self.time
	if not self.const then
		enh_time = self.enhancer:get(enh_time)
	end
	self.enh_time = enh_time
end

function TimeEngine:pause()
	self.timer:pause()
end

function TimeEngine:play()
	self.timer:play()
end

return TimeEngine
