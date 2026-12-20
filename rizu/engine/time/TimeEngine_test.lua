local TimeEngine = require("rizu.engine.time.TimeEngine")

local test = {}

---@param t testing.T
function test.set_global_time(t)
	local ti = TimeEngine()
	ti:setGlobalTime(0)
	ti:play()

	t:eq(ti.time, 0)

	ti:setGlobalTime(1)
	t:eq(ti.time, 1)

	ti:setGlobalTime(2)
	t:eq(ti.time, 2)
end

---@param t testing.T
function test.set_global_time_adjusts_time(t)
	local ti = TimeEngine()
	ti:setGlobalTime(0)
	ti:setAdjustFactor(0.5)
	ti:setAdjustFunction(function() return 10 end)
	ti:play()

	t:eq(ti.time, 0)
	t:eq(ti:getOffsync(), -10)

	ti:setGlobalTime(1)
	t:eq(ti.time, 5)
end

---@param t testing.T
function test.set_global_time_paused(t)
	local ti = TimeEngine()
	ti:setGlobalTime(0)
	ti:setAdjustFactor(1)
	ti:setAdjustFunction(function() return 10 end)

	t:eq(ti.time, 0)

	ti:setGlobalTime(1)
	t:eq(ti.time, 0)
end

---@param t testing.T
function test.set_global_time_adjusts_time(t)
	local ti = TimeEngine()
	ti:setGlobalTime(0)
	ti:setAdjustFactor(1)
	ti:setAdjustFunction(function() return 10 end)
	ti:play()

	t:eq(ti.time, 0)
	t:eq(ti:getOffsync(), -10)

	ti:setGlobalTime(1)
	t:eq(ti.time, 10)
end

---@param t testing.T
function test.set_time_all(t)
	local ti = TimeEngine()
	ti:setGlobalTime(0)
	ti:setAdjustFactor(1)
	ti:setAdjustFunction(function() return 10 end)
	ti:play()

	t:eq(ti.time, 0)

	ti:setTime(2)
	t:eq(ti.time, 2) -- no adjust

	ti:setTime(1)
	t:eq(ti.time, 1) -- can go backwards
end

---@param t testing.T
function test.audio_slowdown_is_latched_for_the_attempt(t)
	local clock = TimeEngine()
	local audio = 0
	clock:setAdjustFunction(function() return audio end)
	clock:setAdjustFactor(0.1)
	clock:setGlobalTime(0)
	clock:setRate(1.5)
	clock:play()
	for i = 1, 200 do
		audio = i * 0.01 * 1.5 * 0.8
		clock:setGlobalTime(i * 0.01)
	end
	t:assert(clock.audio_slowdown)
	clock:pause()
	clock:setTime(0)
	clock:play()
	t:assert(clock.audio_slowdown)
	t:assert(not TimeEngine().audio_slowdown)
end

---@param t testing.T
function test.audio_speed_tolerates_resync_and_transient_lag(t)
	local clock = TimeEngine()
	local audio = 0
	clock:setAdjustFunction(function() return audio end)
	clock:setGlobalTime(0)
	clock:play()
	for i = 1, 200 do
		audio = i * 0.01 - 0.15
		if i >= 100 and i < 120 then audio = audio - 0.16 end
		clock:setGlobalTime(i * 0.01)
	end
	clock:pause()
	clock:setGlobalTime(50)
	clock:setTime(-2)
	clock:setRate(0.75)
	clock:play()
	for i = 1, 300 do
		audio = -2 + i * 0.75 * 0.9995
		clock:setGlobalTime(50 + i)
	end
	t:assert(not clock.audio_slowdown)
end

return test
