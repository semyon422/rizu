local LoopLimiter = require("rizu.loop.LoopLimiter")

local test = {}

---@param rate number
---@return table
local function stub_refreshrate(rate)
	local old_love = love
	_G.love = {
		window = {
			getMode = function()
				return 1920, 1080, {refreshrate = rate}
			end,
		},
		timer = {getTime = os.clock},
	}
	return old_love --[[@as table]]
end

---@param t testing.T
function test.present_pacing_anchors_to_frame_start(t)
	local old_love = stub_refreshrate(144)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	limiter:setVsync(1)
	limiter.fps_limit = 240

	local target, to_sleep = limiter:limit(10, 10.002)
	t:aeq(target, 10 + 1 / 144, 1e-9)
	t:aeq(to_sleep, target - 10.002 - limiter.spin_tail, 1e-9)

	_G.love = old_love
end

---@param t testing.T
function test.present_pacing_falls_back_to_fps_limit(t)
	local old_love = stub_refreshrate(0)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	limiter:setVsync(1)
	limiter.fps_limit = 240

	local target = limiter:limit(10, 10.002)
	t:aeq(target, 10 + 1 / 240, 1e-9)

	_G.love = old_love
end

---@param t testing.T
function test.no_pacing_without_vsync(t)
	local old_love = stub_refreshrate(144)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	limiter:reset(10)

	local target, to_sleep = limiter:limit(10, 10.001)
	t:aeq(target, 10 + 1 / 240, 1e-9)
	-- busy_loop_ratio is 0, so the spin tail alone is reserved.
	t:aeq(to_sleep, target - 10.001 - limiter.spin_tail, 1e-9)

	_G.love = old_love
end

---@param t testing.T
function test.unlimited_never_paces_or_sleeps(t)
	local old_love = stub_refreshrate(144)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	limiter:setVsync(1)
	limiter.unlimited_fps = true

	local target, to_sleep = limiter:limit(10, 10.002)
	t:eq(target, 10.002)
	t:eq(to_sleep, 0)

	_G.love = old_love
end

---@param t testing.T
function test.set_vsync_invalidates_cached_refresh_rate(t)
	local old_love = stub_refreshrate(144)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	limiter:setVsync(1)
	t:eq(limiter:getRefreshRate(), 144)

	limiter:setVsync(1)
	t:eq(limiter:getRefreshRate(), 144)
	t:eq(limiter.refresh_rate, 144)

	limiter:setVsync(0)
	t:eq(limiter.refresh_rate, 0)

	_G.love = old_love
end

---@param t testing.T
function test.busy_wait_is_noop_for_passed_targets(t)
	local old_love = stub_refreshrate(0)
	local limiter = LoopLimiter({} --[[@as rizu.Loop]])
	-- Target 0 is always in the past: must return immediately, not spin.
	limiter:busyWait(0)
	t:assert(true)

	_G.love = old_love
end

return test
