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
function test.seventh_playback_discrepancy_blocks_submission(t)
	for _, speed in ipairs({0.75, 1.25}) do
		local clock = TimeEngine()
		local audio = 0
		clock:setAdjustFunction(function() return audio end)
		clock:setGlobalTime(0)
		clock:setRate(1.5)
		clock:play()
		for i = 1, 550 do
			audio = i * 0.01 * 1.5 * speed
			clock:setGlobalTime(i * 0.01)
		end
		t:eq(clock.playback_discrepancies, 6)
		t:assert(clock.playback_rate_valid)
		for i = 551, 620 do
			audio = i * 0.01 * 1.5 * speed
			clock:setGlobalTime(i * 0.01)
		end
		t:eq(clock.playback_discrepancies, 7)
		clock:setTime(0)
		t:assert(not clock.playback_rate_valid)
		t:assert(TimeEngine().playback_rate_valid)
	end
end

---@param t testing.T
function test.playback_validation_tolerates_isolated_stalls_and_seeks(t)
	local clock = TimeEngine()
	local audio = 0
	clock:setAdjustFunction(function() return audio end)
	clock:setGlobalTime(0)
	clock:play()
	for i = 1, 300 do
		local now = i / 100
		audio = now - math.min(0.12, math.max(0, now - 1))
		clock:setGlobalTime(now)
	end
	t:eq(clock.playback_discrepancies, 0)
	audio = 5
	clock:setGlobalTime(4)
	audio = 6
	clock:setGlobalTime(5)
	clock:pause()
	clock:setGlobalTime(50)
	clock:setRate(0.75)
	clock:play()
	audio = 6.75
	clock:setGlobalTime(51)
	clock:setTime(-2)
	audio = -1.25
	clock:setGlobalTime(52)
	t:eq(clock.playback_discrepancies, 1)
end

return test
