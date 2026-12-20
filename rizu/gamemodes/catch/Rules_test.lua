local TestChart = require("rizu.gameplay.modes.TestChart")
local ModeNotes = require("chart.model.ModeNotes")
local Rules = require("rizu.gamemodes.catch.Rules")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local RhythmEngine = require("rizu.gamemodes.catch.Engine")
local GameplaySession = require("rizu.gameplay.GameplaySession")
local ReplayFrames = require("rizu.engine.replay.ReplayFrames")
local TestChartFactory = require("sea.chart.TestChartFactory")
local test = {}

---@return table
local function chart()
	return {circle_size = 5, approach_rate = 5, objects = {
		{time = 1, x = 100, kind = "fruit", sounds = {}},
		{time = 1.1, x = 450, kind = "fruit", sounds = {}},
		{time = 2, x = 300, kind = "droplet", sounds = {}},
		{time = 2.2, x = 300, kind = "tiny", sounds = {}},
	}}
end

---@param t testing.T
function test.autoplay_earns_hyperdash_without_position_teleport(t)
	local c = chart()
	local rules = Rules(TestChart.create(c, "catch"))
	t:eq(rules.hyper_targets[1], 2)
	for _, frame in ipairs(Rules.autoplay(TestChart.create(c, "catch"))) do
		t:eq(frame.event.pos, nil)
		rules:receive(frame.event, frame.time)
	end
	rules:update(4)
	t:eq(rules.hits, 3)
	t:eq(rules.misses, 0)
	t:eq(rules.bonus_hits, 1)
end

---@param t testing.T
function test.movement_boundaries_dash_and_independent_sources(t)
	local rules = Rules(TestChart.create(chart(), "catch"))
	rules:receive(VirtualInputEvent(1, true, 1), 0)
	rules:receive(VirtualInputEvent(4, true, 1), 0)
	rules:receive(VirtualInputEvent(1, false, 1), 0)
	rules:update(0.2)
	t:aeq(rules.x, 156, 1e-8)
	rules:receive(VirtualInputEvent(3, true, 1), 0.2)
	rules:update(0.4)
	t:eq(rules.x, 0)
	rules:receive(VirtualInputEvent(2, true, 1), 0.4)
	rules:update(0.5)
	t:eq(rules.x, 0)
end

---@param t testing.T
function test.recorded_actions_replay_at_different_frame_rates(t)
	---@return rizu.gamemodes.catch.Engine
	---@return rizu.GameplaySession
	local function session()
		local res = TestChartFactory():create("4key", {{time = 1, column = 1}})
		local layer = res.chart.layers.main --[[@as chart.AbsoluteLayer]]
		ModeNotes.write(res.chart, layer, layer.visuals[""], "catch", chart())
		res.chart:compute()
		res.chartmeta.mode = "catch"
		local re = RhythmEngine()
		re:setChart(res.chart, res.chartmeta, res.chartdiff)
		re:load(); re:setRate(1.5); re:setPlayTime(0, 4); re:setGlobalTime(0); re:setTime(-1); re:play()
		return re, GameplaySession(re)
	end
	local re, manual = session()
	for _, frame in ipairs(Rules.autoplay(TestChart.create(chart(), "catch"))) do manual:receive(frame.event, (frame.time + 1) / 1.5) end
	manual:update(5)
	t:eq(re.rules.hits, 3)
	t:eq(manual:hasResult(), false)
	local frames = ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames()))
	for _, step in ipairs({1 / 30, 1 / 144, 0.37, 5}) do
		local engine, replay = session()
		replay:setPlayType("replay"); replay:setReplayFrames(frames)
		for time = step, 5 + step, step do replay:update(time) end
		t:eq(engine.rules.hits, re.rules.hits)
		t:eq(engine.rules.misses, re.rules.misses)
		t:eq(engine.rules.score, re.rules.score)
		t:eq(engine.rules.accuracy, re.rules.accuracy)
		t:aeq(assert(engine.healthsSource):getHealths(), assert(re.healthsSource):getHealths(), 1e-8)
		for i, e in ipairs(engine.rules.events) do
			t:eq(e.hit, re.rules.events[i].hit)
			t:aeq(e.x, re.rules.events[i].x, 1e-7)
		end
	end
end

---@param t testing.T
function test.backward_clock_correction_does_not_integrate_movement_twice(t)
	local rules = Rules(TestChart.create(chart(), "catch"))
	rules:update(-2)
	rules:receive(VirtualInputEvent(2, true, 2), -2)
	rules:receive(VirtualInputEvent(3, true, 2), -2)
	rules:update(-1.95)
	rules:update(-1.97)
	rules:update(-1.9)
	t:aeq(rules.x, 356, 1e-7)
end

---@param t testing.T
function test.motion_is_independent_of_update_partition(t)
	---@param step number
	---@return rizu.gamemodes.catch.Judgement[]
	local function simulate(step)
		local rules = Rules(TestChart.create(chart(), "catch"))
		local frames = Rules.autoplay(TestChart.create(chart(), "catch"))
		local now = frames[1].time
		for _, frame in ipairs(frames) do
			while now + step < frame.time do
				now = now + step
				rules:update(now)
			end
			rules:receive(frame.event, frame.time)
			now = frame.time
		end
		rules:update(4)
		return rules.events
	end
	local expected = simulate(10)
	for _, step in ipairs({1 / 30, 1 / 144, 0.001}) do
		t:tdeq(simulate(step), expected)
	end
end

---@param t testing.T
function test.equal_time_objects_keep_autoplay_frames_ordered(t)
	local c = chart()
	table.insert(c.objects, 2, {time = 1, x = 100, kind = "tiny", sounds = {}})
	local rules = Rules(TestChart.create(c, "catch"))
	local previous = -math.huge
	for _, frame in ipairs(Rules.autoplay(TestChart.create(c, "catch"))) do
		t:assert(frame.time >= previous)
		previous = frame.time
		rules:receive(frame.event, frame.time)
	end
	rules:update(4)
	t:eq(rules.hits, 3)
	t:eq(rules.bonus_hits, 2)
end

---@param t testing.T
function test.fruit_combo_bonus_and_bonus_object_accuracy(t)
	local rules = Rules(TestChart.create({circle_size = 5, approach_rate = 5, peppy_stars = 4, objects = {
		{time = 1, x = 256, kind = "fruit"},
		{time = 2, x = 256, kind = "droplet"},
		{time = 3, x = 256, kind = "tiny"},
		{time = 4, x = 0, kind = "tiny"},
		{time = 5, x = 256, kind = "banana"},
		{time = 6, x = 0, kind = "banana"},
		{time = 7, x = 256, kind = "fruit", new_combo = true},
		{time = 8, x = 0, kind = "droplet"},
	}}, "catch"))
	t:eq(rules.accuracy, 1)
	rules:update(7.5)
	t:eq(rules.score, 300 + 100 + 10 + 1100 + 300 + 48)
	t:eq(rules.accuracy, 4 / 5)
	t:eq(rules.combo, 3)
	rules:update(9)
	t:eq(rules.combo, 0)
	t:eq(rules.max_combo, 3)
	t:eq(rules.accuracy, 4 / 6)
end

---@param t testing.T
function test.hp_drain_breaks_and_combo_recovery(t)
	local rules = Rules(TestChart.create({circle_size = 5, approach_rate = 5, hp_drain_rate = 5,
		breaks = {{start = 2, finish = 5}}, objects = {
		{time = 1, x = 0, kind = "fruit"},
		{time = 6, x = 256, kind = "fruit"},
		{time = 7, x = 256, kind = "fruit", new_combo = true},
	}}, "catch"))
	local health = rules.health
	t:eq(health.hp, 200)
	rules:update(2)
	local hp = 200 - 2.2 * health.drain - 25
	t:aeq(health.hp, hp, 1e-8)
	rules:update(6)
	t:aeq(health.hp, hp, 1e-8)
	rules:update(7)
	hp = hp + 6 * health.normal - health.drain
	t:aeq(health.hp, hp, 1e-8)
	rules:update(8)
	t:aeq(health.hp, math.min(200, hp + 6 * health.normal + 14 * health.combo), 1e-8)
end

---@param t testing.T
function test.empty_gauge_stays_failed_after_a_catch(t)
	local objects = {} ---@type table[]
	for i = 1, 10 do objects[i] = {time = i, x = 0, kind = "fruit"} end
	objects[11] = {time = 11, x = 256, kind = "fruit"}
	local rules = Rules(TestChart.create({circle_size = 5, approach_rate = 5, objects = objects}, "catch"))
	rules:update(12)
	t:eq(rules.hits, 1)
	t:eq(rules.health:isFailed(), true)
	t:eq(rules.health.hp, 0)
end

return test
