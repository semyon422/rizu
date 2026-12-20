local TestChart = require("rizu.gameplay.modes.TestChart")
local ModeNotes = require("chart.model.ModeNotes")
local CircleRules = require("rizu.gamemodes.osu.CircleRules")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local RhythmEngine = require("rizu.gamemodes.osu.Engine")
local GameplaySession = require("rizu.gameplay.GameplaySession")
local ReplayFrames = require("rizu.engine.replay.ReplayFrames")
local TestChartFactory = require("sea.chart.TestChartFactory")

local test = {}

---@return table
local function chart()
	return {
		circle_size = 5, approach_rate = 5, overall_difficulty = 5,
		objects = {
			{time = 1, x = 100, y = 100, kind = "circle", sounds = {}},
			{time = 1, x = 300, y = 100, kind = "circle", sounds = {}},
			{time = 2, x = 200, y = 200, kind = "circle", sounds = {}},
		},
	}
end

---@param t testing.T
function test.spatial_hits_note_lock_and_deadlines(t)
	local rules = CircleRules(TestChart.create(chart(), "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {300, 100}), 1)
	t:eq(rules.hits, 0)
	rules:receive(VirtualInputEvent(1, false, 1), 1)
	rules:receive(VirtualInputEvent(0, nil, 1, {100, 100}), 1)
	t:eq(rules.hits, 0)
	rules:receive(VirtualInputEvent(1, true, 1), 1)
	t:eq(rules.hits, 1)
	t:eq(rules.head_times[1], 1)
	rules:receive(VirtualInputEvent(1, true, 1, {300, 100}), 1)
	t:eq(rules.hits, 1)
	rules:receive(VirtualInputEvent(2, true, 1), 1)
	t:eq(rules.hits, 2)
	rules:update(10)
	t:eq(rules.misses, 1)
	t:aeq(rules.events[3].time, 2.15, 1e-9)
	t:aeq(rules.head_times[3], 2.15, 1e-9)
end

---@param t testing.T
function test.paused_state_does_not_hit_or_press_again_on_resume(t)
	local rules = CircleRules(TestChart.create(chart(), "osu"))
	rules:receive(VirtualInputEvent(1, true, 2, {100, 100}), 1)
	rules:receive(VirtualInputEvent(1, true, 1), 1)
	t:eq(rules.hits, 0)
	rules:receive(VirtualInputEvent(1, false, 1), 1)
	rules:receive(VirtualInputEvent(1, true, 1), 1)
	t:eq(rules.hits, 1)
end

---@param rate number
---@return rizu.gamemodes.osu.Engine
---@return rizu.GameplaySession
---@param aim table?
local function session(rate, aim)
	local res = TestChartFactory():create("4key", {{time = 1, column = 1}})
	ModeNotes.write(res.chart, res.chart.layers.main, res.chart.layers.main.visuals[""], "osu", aim or chart())
	res.chart:compute()
	res.chartmeta.mode = "osu"
	local re = RhythmEngine()
	re:setChart(res.chart, res.chartmeta, res.chartdiff)
	re:load()
	re:setRate(rate)
	re:setPlayTime(0, 4)
	re:setGlobalTime(0)
	re:play()
	return re, GameplaySession(re)
end

---@param t testing.T
function test.manual_recording_and_replay_match_at_different_rates_and_frames(t)
	for _, rate in ipairs({0.75, 1, 1.5}) do
		local re, manual = session(rate)
		for _, frame in ipairs(CircleRules.autoplay(TestChart.create(chart(), "osu"))) do
			manual:receive(frame.event, frame.time / rate)
		end
		manual:update(5)
		t:eq(re.rules.hits, 3)
		t:eq(manual:hasResult(), false)
		local frames = ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames()))
		for _, step in ipairs({1 / 30, 1 / 60, 1 / 144, 0.37, 5}) do
			local replay_re, replay = session(rate)
			replay:setPlayType("replay")
			replay:setReplayFrames(frames)
			for time = step, 5 + step, step do
				replay:update(time)
			end
			t:tdeq(replay_re.rules.events, re.rules.events)
		end
	end
end

---@param t testing.T
function test.autoplay_uses_replay_input_and_recording_snapshots(t)
	local re, auto = session(1)
	auto:setPlayType("auto")
	auto:update(5)
	t:eq(re.rules.hits, 3)
	local _, manual = session(1)
	local event = VirtualInputEvent(1, true, 1, {100, 100})
	manual:receive(event, 1)
	event.pos[1] = 999
	event.value = false
	t:eq(manual.replay_recorder.frames[1].event.pos[1], 100)
	t:eq(manual.replay_recorder.frames[1].event.value, true)
end

---@param t testing.T
function test.pause_recording_replays_without_spurious_hits(t)
	local re, manual = session(1)
	manual:update(1.03)
	manual:pause()
	manual:receive(VirtualInputEvent(1, true, 1, {100, 100}), 2)
	t:eq(re.rules.hits, 0)
	manual:play()
	manual:receive(VirtualInputEvent(1, false, 1), 2)
	manual:receive(VirtualInputEvent(1, true, 1, {100, 100}), 2)
	manual:update(5)
	local replay_re, replay = session(1)
	replay:setPlayType("replay")
	replay:setReplayFrames(ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames())))
	replay:update(5)
	t:tdeq(replay_re.rules.events, re.rules.events)
	t:eq(re.rules.hits, 1)
end

---@return table
local function sliderChart()
	local aim = chart()
	aim.format_version, aim.slider_multiplier, aim.slider_tick_rate = 14, 1, 1
	aim.timing_points = {{offset = 0, beatLength = 500}}
	aim.objects = {{time = 1, x = 100, y = 100, kind = "slider", sounds = {},
		slider = {curve_type = "L", controls = {{100, 100}, {400, 100}}, length = 300, spans = 2}},
		{time = 5, x = 100, y = 100, kind = "circle", sounds = {}}}
	return aim
end

---@param t testing.T
function test.slider_autoplay_manual_and_binary_replay_match(t)
	local aim = sliderChart()
	for _, rate in ipairs({0.75, 1, 1.5}) do
				local re, manual = session(rate, aim)
		for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do
			manual:receive(frame.event, frame.time / rate)
		end
		manual:update(10)
		t:eq(re.rules.hits, 2)
		t:eq(re.rules.checkpoint_hits, 6)
		t:eq(re.rules.checkpoint_misses, 0)
		local frames = ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames()))
		for _, step in ipairs({1 / 30, 1 / 144, 0.37, 10}) do
			local engine, replay = session(rate, aim)
			replay:setPlayType("replay")
			replay:setReplayFrames(frames)
			for time = step, 10 + step, step do replay:update(time) end
			t:aeq(engine.rules.health.hp, re.rules.health.hp, 1e-8)
			t:tdeq(engine.rules.events, re.rules.events)
			t:tdeq(engine.rules.checkpoint_events, re.rules.checkpoint_events)
		end
	end
end

---@param t testing.T
function test.slider_recovers_for_partial_credit(t)
	local rules = CircleRules(TestChart.create(sliderChart(), "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	rules:receive(VirtualInputEvent(1, false, 1), 1.4)
	rules:update(1.6)
	t:eq(rules.checkpoint_misses, 1)
	rules:receive(VirtualInputEvent(2, true, 1, {300, 100}), 2)
	rules:receive(VirtualInputEvent(0, nil, 1, {400, 100}), 2.5)
	rules:receive(VirtualInputEvent(0, nil, 1, {300, 100}), 3)
	rules:receive(VirtualInputEvent(0, nil, 1, {200, 100}), 3.5)
	rules:receive(VirtualInputEvent(0, nil, 1, {100, 100}), 3.95)
	rules:update(4.1)
	t:eq(rules.events[1].value, 100)
	t:eq(rules.combo, 5)
	t:eq(rules.score, 236)
	t:eq(rules.checkpoint_hits, 5)
end

---@param t testing.T
function test.slider_body_does_not_lock_later_heads(t)
	local aim = sliderChart()
	aim.objects[2].time = 2
	local rules = CircleRules(TestChart.create(aim, "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	rules:receive(VirtualInputEvent(2, true, 1, {100, 100}), 2)
	t:eq(rules.heads[2], "hit")
	t:eq(rules.states[1], nil)
	t:eq(rules.states[2], "hit")
end

---@param t testing.T
function test.slider_pause_release_round_trip(t)
	local aim = sliderChart()
	local re, manual = session(1, aim)
	manual:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	manual:update(1.5)
	manual:pause()
	manual:receive(VirtualInputEvent(1, false, 1, {200, 100}), 2)
	manual:play()
	manual:update(6)
	local engine, replay = session(1, aim)
	replay:setPlayType("replay")
	replay:setReplayFrames(ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames())))
	replay:update(10)
	t:tdeq(engine.rules.events, re.rules.events)
	t:tdeq(engine.rules.checkpoint_events, re.rules.checkpoint_events)
	t:eq(re.rules.checkpoint_hits, 0)
	t:eq(re.rules.events[1].value, 50)
end

---@return table
local function spinnerChart()
	local aim = chart()
	aim.objects = {
		{time = 1, end_time = 3, x = 256, y = 192, kind = "spinner", sounds = {}},
		{time = 3, x = 100, y = 100, kind = "circle", sounds = {}},
	}
	return aim
end

---@param t testing.T
function test.spinner_autoplay_and_manual_binary_replay(t)
	local aim = spinnerChart()
	for _, rate in ipairs({0.75, 1, 1.5}) do
				local re, manual = session(rate, aim)
		for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do manual:receive(frame.event, frame.time / rate) end
		manual:update(10)
		t:eq(re.rules.hits, 2)
		local frames = ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames()))
		for _, step in ipairs({1 / 30, 1 / 144, 0.37, 10}) do
			local engine, replay = session(rate, aim)
			replay:setPlayType("replay")
			replay:setReplayFrames(frames)
			for time = step, 10 + step, step do replay:update(time) end
			t:aeq(engine.rules.health.hp, re.rules.health.hp, 1e-8)
			t:tdeq(engine.rules.events, re.rules.events)
			t:eq(engine.rules.spinners[1].angle_sum, re.rules.spinners[1].angle_sum)
		end
	end
	local engine, auto = session(1, aim)
	auto:setPlayType("auto")
	auto:update(10)
	t:eq(engine.rules.hits, 2)
end

---@param t testing.T
function test.spinner_no_input_misses_and_expiry_is_inclusive(t)
	local rules = CircleRules(TestChart.create(spinnerChart(), "osu"))
	rules:update(3)
	t:eq(rules.states[1], nil)
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 3)
	t:eq(rules.states[2], "hit")
	rules:update(4)
	t:eq(rules.states[1], "miss")
	t:eq(rules.events[2].time, 3)
end

---@param t testing.T
function test.spinner_pause_without_motion_resets_replay_baseline(t)
	local aim = spinnerChart()
	local re, manual = session(1, aim)
	manual:receive(VirtualInputEvent(1, true, 1, {356, 192}), 1)
	manual:receive(VirtualInputEvent(0, nil, 1, {256, 292}), 1.1)
	manual:pause()
	t:eq(re.rules.spinners[1].last_angle, nil)
	manual:play()
	manual:receive(VirtualInputEvent(0, nil, 1, {156, 192}), 1.2)
	t:aeq(re.rules.spinners[1]:getTurns(), 0.25, 1e-9)
	manual:update(10)
	local engine, replay = session(1, aim)
	replay:setPlayType("replay")
	replay:setReplayFrames(ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames())))
	replay:update(10)
	t:tdeq(engine.rules.events, re.rules.events)
	t:eq(engine.rules.spinners[1].angle_sum, re.rules.spinners[1].angle_sum)
end

---@param t testing.T
function test.stacked_slider_autoplay_and_replay_share_geometry(t)
	local aim = sliderChart()
	aim.stack_leniency = 0.7
	aim.objects[2].time = 4.1
	local re, manual = session(1.5, aim)
	t:eq(re.rules.objects[2].stack_height, -1)
	for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do manual:receive(frame.event, frame.time / 1.5) end
	manual:update(10)
	t:eq(re.rules.hits, 2)
	local engine, replay = session(1.5, aim)
	replay:setPlayType("replay")
	replay:setReplayFrames(ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames())))
	replay:update(10)
	t:tdeq(engine.rules.events, re.rules.events)
	t:tdeq(engine.rules.checkpoint_events, re.rules.checkpoint_events)
	local auto_engine, auto = session(1, aim)
	auto:setPlayType("auto")
	auto:update(10)
	t:eq(auto_engine.rules.hits, 2)
	t:eq(auto_engine.rules.objects[2].x, re.rules.objects[2].x)
end

---@param t testing.T
function test.tracking_detects_short_release_and_motion_between_ticks(t)
	local aim = sliderChart()
	for _, motion in ipairs({false, true}) do
		local rules = CircleRules(TestChart.create(aim, "osu"))
		for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do
			if frame.time > 1.25 and not rules.sliders[1].tracking_broken then
				local bad = motion and VirtualInputEvent(0, nil, 1, {500, 300}) or VirtualInputEvent(1, false, 1)
				local good = motion and VirtualInputEvent(0, nil, 1, {150, 100}) or VirtualInputEvent(1, true, 1)
				rules:receive(bad, 1.25001)
				rules:receive(good, 1.25002)
			end
			rules:receive(frame.event, frame.time)
		end
		rules:update(10)
		t:eq(rules.tracking_breaks, 1)
		t:eq(rules.events[1].value, 300)
	end
end

---@param t testing.T
function test.tail_release_after_early_checkpoint_is_accepted(t)
	local aim = sliderChart()
	local rules = CircleRules(TestChart.create(aim, "osu"))
	for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do
		if frame.time <= 3.97 then
			rules:receive(frame.event, frame.time)
		end
	end
	rules:receive(VirtualInputEvent(1, false, 1), 3.97)
	rules:update(4.1)
	t:aeq(rules.sliders[1].tail_time, 3.964, 1e-9)
	t:eq(rules.states[1], "hit")
end

---@param t testing.T
function test.stationary_cursor_breaks_between_matching_endpoints(t)
	local aim = sliderChart()
	aim.objects[1].slider.length = 100
	aim.objects[1].slider.controls = {{100, 100}, {200, 100}}
	local rules = CircleRules(TestChart.create(aim, "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	rules:update(1.49)
	t:eq(rules.tracking_breaks, 1)
end

---@param t testing.T
function test.tracking_break_and_early_tail_replay_across_frame_rates(t)
	local aim = sliderChart()
	local re, manual = session(1.5, aim)
	local interrupted = false
	for _, frame in ipairs(CircleRules.autoplay(TestChart.create(aim, "osu"))) do
		if frame.time > 1.25 and not interrupted then
			manual:receive(VirtualInputEvent(1, false, 1), 1.25001 / 1.5)
			manual:receive(VirtualInputEvent(1, true, 1), 1.25002 / 1.5)
			interrupted = true
		end
		manual:receive(frame.event, frame.time / 1.5)
	end
	manual:update(10)
	local frames = ReplayFrames.decode(ReplayFrames.encode(manual.replay_recorder:getFrames()))
	for _, step in ipairs({1 / 30, 1 / 144, 0.37, 10}) do
		local engine, replay = session(1.5, aim)
		replay:setPlayType("replay")
		replay:setReplayFrames(frames)
		for time = step, 10 + step, step do replay:update(time) end
		t:tdeq(engine.rules.events, re.rules.events)
		t:tdeq(engine.rules.checkpoint_events, re.rules.checkpoint_events)
		t:eq(engine.rules.tracking_breaks, 1)
		t:eq(engine.rules.score, re.rules.score)
	end
end

---@param t testing.T
function test.od_windows_and_early_misses(t)
	for _, case in ipairs({
		{0, 79, 300}, {0, 80, 100}, {0, 140, 50}, {0, 200, 0},
		{5, -50, 100}, {5, -100, 50}, {5, -150, 0}, {5, -399, 0},
		{8.25, 29, 300}, {8.25, 30, 100}, {10, 20, 100}, {10, 60, 50}, {10, 100, 0},
	}) do
		local aim = chart()
		aim.overall_difficulty = case[1]
		local rules = CircleRules(TestChart.create(aim, "osu"))
		local index = rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1 + case[2] / 1000)
		t:eq(rules.events[1].value, case[3])
		t:eq(index ~= nil, case[3] > 0)
	end
	local rules = CircleRules(TestChart.create(chart(), "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 0.6)
	t:eq(#rules.events, 0)
end

---@param t testing.T
function test.score_combo_and_accuracy(t)
	local aim = chart()
	aim.peppy_stars = 4
	local rules = CircleRules(TestChart.create(aim, "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	rules:receive(VirtualInputEvent(2, true, 1, {300, 100}), 1.05)
	rules:receive(VirtualInputEvent(3, true, 1, {200, 200}), 2.1)
	t:eq(rules.score, 458)
	t:eq(rules.accuracy, 0.5)
	t:eq(rules.max_combo, 3)
	t:eq(rules.counts[50], 1)
	t:eq(rules.combo_time, 2.1)
	rules:updateCombo(false, 2.2)
	rules:updateCombo(false, 2.3)
	t:eq(rules.previous_combo, 3)
	t:eq(rules.combo_time, 2.2)
end

---@param t testing.T
function test.hp_drain_breaks_and_misses(t)
	local aim = chart()
	aim.hp_drain_rate = 10
	local last = aim.objects[3] ---@type chart.osu.AimObject
	last.time = 10
	aim.breaks = {{start = 2, finish = 8}}
	local rules = CircleRules(TestChart.create(aim, "osu"))
	local health = rules.health
	rules:update(-1)
	t:eq(health.hp, 200)
	rules:update(1)
	t:aeq(health.hp, 200 - 1.2 * health.drain, 1e-9)
	local hp = health.hp
	rules:update(9)
	t:aeq(health.hp, hp - 80, 1e-9)
	rules:update(20)
	t:aeq(health.hp, hp - 120, 1e-9)
end

---@param t testing.T
function test.hp_recovery_combo_bonus_and_failure(t)
	local engine = session(1)
	local rules = engine.rules
	local health = rules.health
	health.hp = 100
	rules:judge(1, 1, 100)
	rules:judge(2, 1, 300)
	rules:judge(3, 2, 300)
	t:aeq(health.hp, 100 + 14.2 * health.normal + 10 * health.combo, 1e-9)
	t:eq(assert(engine.healthsSource):isFailed(), false)
	engine = session(1)
	health = engine.rules.health
	health.hp = 20
	engine.rules:update(10)
	t:eq(health.hp, 0)
	health:increase(4)
	t:eq(health.hp, 0)
	t:eq(assert(engine.healthsSource):isFailed(), true)
end

---@param t testing.T
function test.slider_parts_and_spinner_turns_restore_hp(t)
	local rules = CircleRules(TestChart.create(sliderChart(), "osu"))
	rules:update(1)
	local health = rules.health
	health.hp = 100
	rules:receive(VirtualInputEvent(1, true, 1, {100, 100}), 1)
	t:aeq(health.hp, 100 + 4 * health.normal, 1e-9)
	rules:update(1.51)
	t:aeq(health.hp, 100 + 4 * health.normal - 0.51 * health.drain - 15, 1e-9)

	rules = CircleRules(TestChart.create(spinnerChart(), "osu"))
	rules:receive(VirtualInputEvent(1, true, 1, {356, 192}), 1)
	health = rules.health
	health.hp = 100
	rules:receive(VirtualInputEvent(0, nil, 1, {156, 192}), 1.1)
	t:aeq(health.hp, 100 - 0.1 * health.drain + 1.7 * health.normal, 1e-9)
end

return test
