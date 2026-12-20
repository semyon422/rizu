local TestChart = require("rizu.gameplay.modes.TestChart")
local Rules = require("rizu.gamemodes.taiko.Rules")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local test = {}

---@return {overall_difficulty: number, objects: table[], peppy_stars: integer?}
local function chart()
	return {overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don", big = false, target = 1, sounds = {}},
		{time = 2, end_time = 2, kind = "note", color = "kat", big = true, target = 1, sounds = {}},
		{time = 3, end_time = 4, kind = "roll", color = "don", big = false, target = 4, sounds = {}},
		{time = 5, end_time = 6, kind = "spinner", color = "don", big = false, target = 5, sounds = {}},
	}}
end

---@param rules rizu.gamemodes.taiko.Rules
---@param id integer
---@param time number
local function tap(rules, id, time)
	rules:receive(VirtualInputEvent(id, true, 1), time)
	rules:receive(VirtualInputEvent(id, false, 1), time)
end

---@param t testing.T
function test.wrong_color_and_two_distinct_hands(t)
	local rules = Rules(TestChart.create(chart(), "taiko"))
	tap(rules, 3, 1)
	t:eq(rules.misses, 1)
	rules:receive(VirtualInputEvent(3, true, 1), 2)
	rules:update(2.01)
	rules:receive(VirtualInputEvent(3, true, 1), 2.015)
	t:eq(rules.doubles, 0)
	rules:receive(VirtualInputEvent(4, true, 1), 2.025)
	t:eq(rules.doubles, 1)
	t:eq(rules.hits, 1)
end

---@param t testing.T
function test.late_second_hand_and_released_first_hand_are_single(t)
	for _, released in ipairs({true, false}) do
		local rules = Rules(TestChart.create(chart(), "taiko"))
		rules:receive(VirtualInputEvent(3, true, 1), 2)
		if released then rules:receive(VirtualInputEvent(3, false, 1), 2.01) end
		rules:receive(VirtualInputEvent(4, true, 1), released and 2.02 or 2.031)
		rules:update(2.1)
		t:eq(rules.singles, 1)
		t:eq(rules.doubles, 0)
	end
end

---@param t testing.T
function test.roll_needs_edges_and_spinner_needs_alternation(t)
	local rules = Rules(TestChart.create(chart(), "taiko"))
	rules:receive(VirtualInputEvent(1, true, 1), 3)
	rules:receive(VirtualInputEvent(1, true, 1), 3.1)
	t:eq(rules.states[3].count, 1)
	rules:receive(VirtualInputEvent(1, false, 1), 3.1)
	for j = 1, 3 do tap(rules, 1, 3.1 + j * 0.1) end
	t:eq(rules.states[3].result, "hit")
	tap(rules, 1, 5)
	tap(rules, 2, 5.1)
	t:eq(rules.states[4].count, 1)
	for j = 1, 4 do tap(rules, j % 2 == 1 and 3 or 1, 5.1 + j * 0.1) end
	t:eq(rules.states[4].result, "hit")
end

---@param t testing.T
function test.paused_press_never_hits_on_resume(t)
	local rules = Rules(TestChart.create(chart(), "taiko"))
	rules:receive(VirtualInputEvent(1, true, 2), 1)
	rules:receive(VirtualInputEvent(1, true, 1), 1)
	t:eq(rules.hits, 0)
	rules:receive(VirtualInputEvent(1, false, 1), 1)
	tap(rules, 1, 1)
	t:eq(rules.hits, 1)
end

---@param t testing.T
function test.health_and_flight_start_on_the_first_successful_strike(t)
	local data = chart()
	-- A later miss should drain health without creating a flight.
	data.objects[3] = {time = 3, end_time = 3, kind = "note", color = "don"}
	local rules = Rules(TestChart.create(data, "taiko"))
	t:eq(rules.health, 0)
	tap(rules, 1, 1.035)
	local good_health = (2.2 / 6) / (3 * 0.75)
	t:aeq(rules.health, good_health, 1e-9)
	rules:receive(VirtualInputEvent(3, true, 1), 2)
	t:tdeq(rules.note_hits[2], {index = 2, time = 2})
	local great_health = good_health + 1 / (3 * 0.75)
	t:aeq(rules.health, great_health, 1e-9)
	rules:receive(VirtualInputEvent(4, true, 1), 2.01)
	t:eq(rules.health, 1)
	rules:update(3.2)
	t:aeq(rules.health, 1 - 25 * 0.06 / 200, 1e-9)
	t:eq(#rules.note_hits, 2)
end

---@param t testing.T
function test.health_changes_only_on_judgements_and_fails_at_the_end(t)
	local rules = Rules(TestChart.create(chart(), "taiko"))
	tap(rules, 1, 1.05)
	local hp = rules.health
	rules:update(1.8)
	t:eq(rules.health, hp)
	t:eq(rules:isFailed(), false)
	rules:receive(VirtualInputEvent(3, true, 1), 2.05)
	rules:receive(VirtualInputEvent(4, true, 1), 2.05)
	t:eq(rules.health, 2 * hp)
	tap(rules, 1, 3)
	local after_roll = 2 * hp + 0.0001 * 0.06 / 200
	t:aeq(rules.health, after_roll, 1e-12)
	tap(rules, 1, 5)
	t:aeq(rules.health, after_roll, 1e-12)
	rules:update(7)
	t:aeq(rules.health, after_roll - 15 * 0.06 / 200, 1e-12)
	t:eq(rules.combo, 2)
	t:eq(rules:isFailed(), true)
end

---@param t testing.T
function test.engine_gauge_requires_more_than_half_to_pass(t)
	local data = chart()
	for i = 1, 8 do
		data.objects[i] = {time = i, end_time = i, kind = "note", color = "don"}
	end
	local engine = require("rizu.gamemodes.taiko.Engine")()
	engine.chart = TestChart.create(data, "taiko")
	engine:load()
	local gauge = assert(engine.healthsSource)
	for i = 1, 3 do tap(engine.rules, 1, i) end
	t:eq(gauge:getHealths(), gauge:getMaxHealths() / 2)
	t:eq(gauge:isPassed(), false)
	t:eq(gauge:isFailed(), false)
	for i = 4, 8 do tap(engine.rules, 1, i) end
	t:eq(gauge:isPassed(), true)
	t:eq(gauge:isFailed(), false)
end

---@param t testing.T
function test.autoplay_is_identical_across_update_partitions(t)
	---@type rizu.gamemodes.taiko.Judgement[]?
	local expected
	for _, step in ipairs({10, 1 / 30, 1 / 144, 0.017}) do
		local rules = Rules(TestChart.create(chart(), "taiko"))
		local time = 0
		for _, frame in ipairs(Rules.autoplay(TestChart.create(chart(), "taiko"))) do
			while time + step < frame.time do time = time + step; rules:update(time) end
			rules:receive(frame.event, frame.time)
			time = frame.time
		end
		rules:update(7)
		t:eq(rules.score, 4200)
		t:eq(rules.combo, 2)
		t:eq(rules.accuracy, 1)
		t:eq(rules.hits, 4)
		t:eq(rules.misses, 0)
		t:eq(rules.doubles, 1)
		if expected then t:tdeq(rules.events, expected) else expected = rules.events end
	end
end

---@param t testing.T
function test.timing_grades_and_big_note_first_hand(t)
	local rules = Rules(TestChart.create(chart(), "taiko"))
	tap(rules, 1, 1.035)
	t:eq(rules.score, 150)
	t:eq(rules.accuracy, 0.5)
	rules:receive(VirtualInputEvent(3, true, 1), 2.034)
	t:eq(rules.score, 450)
	rules:receive(VirtualInputEvent(4, true, 1), 2.05)
	t:eq(rules.score, 750)
	t:eq(rules.combo, 2)
	t:eq(rules.accuracy, 0.75)
	rules:update(7)
	t:eq(rules.combo, 2)
	t:eq(rules.accuracy, 0.75)
end

---@param t testing.T
function test.combo_bonus_kiai_and_miss(t)
	local data = chart()
	data.peppy_stars = 3
	for i = 1, 12 do
		data.objects[i] = {time = i, end_time = i, kind = "note", color = "don", kiai = i == 11}
	end
	local rules = Rules(TestChart.create(data, "taiko"))
	for i = 1, 11 do tap(rules, 1, i) end
	t:eq(rules.score, 3000 + 436)
	tap(rules, 1, 12.08)
	t:eq(rules.combo, 0)
	t:eq(rules.accuracy, 11 / 12)
end

---@param t testing.T
function test.roll_tick_is_consumed_once(t)
	local data = chart()
	local roll = data.objects[3]
	roll.tick_interval, roll.big, roll.kiai = 0.1, true, true
	local rules = Rules(TestChart.create(data, "taiko"))
	tap(rules, 1, 3)
	tap(rules, 2, 3.01)
	t:eq(rules.score, 864)
	tap(rules, 2, 3.2)
	t:eq(rules.score, 1728)
	t:eq(rules.accuracy, 0)
end

return test
