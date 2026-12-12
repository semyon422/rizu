local class = require("class")
local LoveSleepFunction = require("rizu.loop.sleep.LoveSleepFunction")

---@class rizu.loop.LoopLimiter
---@operator call: rizu.loop.LoopLimiter
local LoopLimiter = class()

---@param loop rizu.Loop
function LoopLimiter:new(loop)
	self.loop = loop
	self.fps_limit = 240
	self.unlimited_fps = false
	self.busy_loop_ratio = 0
	self.target_time = 0
	self.vsync = 0
	self.refresh_rate = 0
	self.present_pacing = true
	-- Sleep up to this far before the target, then spin the rest: a plain
	-- sleep overshoots by more than this on Windows (SDL_Delay jitter), which
	-- would land straight in the frame start otherwise.
	self.spin_tail = 0.0005
	---@type rizu.ISleepFunction
	self.sleep_function = LoveSleepFunction()
end

---@param vsync number
function LoopLimiter:setVsync(vsync)
	if self.vsync ~= vsync then
		self.vsync = vsync
		-- The display may have changed with the mode; re-query on the next frame.
		self.refresh_rate = 0
	end
end

---@return number
function LoopLimiter:getRefreshRate()
	if self.refresh_rate <= 0 and love.window and love.window.getMode then
		local ok, _, _, flags = pcall(love.window.getMode)
		if ok and flags and flags.refreshrate and flags.refreshrate > 0 then
			self.refresh_rate = flags.refreshrate
		end
	end
	return self.refresh_rate
end

---@param time number
function LoopLimiter:reset(time)
	self.target_time = time
end

---@return boolean
function LoopLimiter:shouldSleep()
	return self.fps_limit > 0 and not self.unlimited_fps
end

---@param frame_start_time number
---@param frame_end_time number
---@return number, number
function LoopLimiter:limit(frame_start_time, frame_end_time)
	if self.unlimited_fps then
		return frame_end_time, 0
	end

	-- Present pacing (only with vsync on): anchor the next frame to this
	-- frame's start + one display period. Some present paths (Vulkan
	-- swapchain, DWM queues) return early on one frame and let the next one
	-- reach the display almost immediately, producing uneven long/short
	-- frame pairs that average out to the refresh rate. Anchoring to the
	-- frame start (not an accumulator) removes the bunching, and replacing
	-- the fps limiter here avoids double-sleeping against vsync.
	if self.present_pacing and self.vsync ~= 0 then
		local pace_rate = self:getRefreshRate()
		if pace_rate <= 0 then
			pace_rate = self.fps_limit
		end
		if pace_rate > 0 then
			self.target_time = frame_start_time + 1 / pace_rate
			return self.target_time, self.target_time - frame_end_time - self.spin_tail
		end
	end

	if self.fps_limit <= 0 then
		return frame_end_time, 0
	end

	self.target_time = math.max(self.target_time + 1 / self.fps_limit, frame_end_time)
	local frame_time = 1 / self.fps_limit
	local busy_time = math.max(self.busy_loop_ratio * frame_time, self.spin_tail)
	local to_sleep = self.target_time - frame_end_time - busy_time

	return self.target_time, to_sleep
end

---@param to_sleep number
function LoopLimiter:sleep(to_sleep)
	if to_sleep > 0 then
		self.sleep_function:sleep(to_sleep)
	end
end

function LoopLimiter:busyWait(target_time)
	-- No-op when the target has already passed (overrun, unlimited, no limit).
	while love.timer.getTime() < target_time do end
end

return LoopLimiter
