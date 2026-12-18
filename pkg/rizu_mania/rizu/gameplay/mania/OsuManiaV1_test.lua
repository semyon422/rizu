local Engine = require("rizu.gameplay.mania.Engine")
local TestChartFactory = require("sea.chart.TestChartFactory")
local Timings = require("sea.chart.Timings")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local V5 = require("sea.timings.osumania.OsuManiaV1Timings_v5")
local Score = require("rizu.engine.ScoreEngine.scores.OsuManiaV1Score")
local ChartplayComputedFactory = require("rizu.engine.ChartplayComputedFactory")

local test = {}

---@param notes table[]
local function play(notes)
	local res = TestChartFactory():create("4key", notes)
	local engine = Engine()
	engine:setChart(res.chart, res.chartmeta, res.chartdiff)
	engine:load()
	engine:setAudioEnabled(false)
	engine:setTimings(Timings("osuod", 8))
	engine:setTimingValues(V5:getTimingValues(8))
	engine:setGlobalTime(0)
	engine:play()
	local function input(time, down)
		engine:setTime(time)
		engine:receive(VirtualInputEvent(1, down, 1))
	end
	return engine, engine.score_engine.comboSource --[[@as rizu.OsuManiaV1Score]], input
end

---@param t testing.T
function test.timeout_and_rescore(t)
	local engine, score, input = play({{time = 2, end_time = 3, column = 1}})
	input(2, true)
	engine:setTime(2.35)
	t:eq(score:getCombo(), 3)
	local mid = engine.score_engine:addScoreSystem(Score(6)) --[[@as rizu.OsuManiaV1Score]]
	t:eq(mid:getCombo(), 3)
	input(3.104, false)
	t:eq(score:getCombo(), 10)
	t:eq(score.judge_counter.total, 0)
	engine:setTime(3.127)
	t:eq(score:getLastJudge(), 3)
	t:eq(score:getCombo(), 11)
	t:eq(score:getMaxPossibleCombo(), 11)
	local se = engine.score_engine
	local computed = ChartplayComputedFactory(engine.chartdiff, se):getChartplayComputed()
	t:eq(computed.max_combo, 11)
	t:eq(computed.miss_count, 0)
	local late = se:addScoreSystem(Score(7)) --[[@as rizu.OsuManiaV1Score]]
	t:eq(late:getMaxCombo(), 11)
end

---@param t testing.T
function test.recover_before_next_note(t)
	local engine, score, input = play({{time = 2, end_time = 3, column = 1}, {time = 3.1, column = 1}})
	input(2, true)
	input(2.86, false)
	t:eq(score:getCombo(), 0)
	t:eq(score.judge_counter.total, 0)
	input(2.95, true)
	input(3, false)
	t:eq(score:getLastJudge(), 5)
	t:eq(score:getCombo(), 1)
	input(3.1, true)
	t:eq(score:getCombo(), 2)
	engine:setTime(math.huge)
	t:eq(score.judge_counter.total, 2)
end

---@param t testing.T
function test.late_head_and_unpressed_timeout(t)
	local engine, score, input = play({{time = 2, end_time = 3, column = 1}, {time = 4, end_time = 5, column = 1}})
	input(2.115, true)
	t:eq(engine.score_engine.events[1].new_state, "startPassedPressed")
	input(3, false)
	t:eq(score:getLastJudge(), 5)
	engine:setTime(4.128)
	t:eq(score:getCombo(), 0)
	engine:setTime(5.103)
	t:eq(score:getLastJudge(), 6)
end

---@param t testing.T
function test.fractional_od(t)
	local tvs = V5:getTimingValues(8.5)
	local score = Score(8.5)
	t:tdeq(score.windows, {0.016, 0.038, 0.071, 0.101, 0.125, 0.162})
	t:tdeq(tvs.LongNoteStart.hit, {-0.125, 0.125})
	t:tdeq(tvs.LongNoteEnd.hit, {-0.125, 0.101})
	t:assert(V5:match(tvs))
end

---@param t testing.T
function test.tick_bonus_and_health(t)
	local score = Score(8)
	score:load({notes_count = 2})
	score:addCounter(6)
	score.combo = 383
	score:receive({
		index = 1, time = 2, hold_end_time = 2.2, delta_time = 0, column = "key1",
		type = "hold", old_state = "clear", new_state = "startPassedPressed",
	})
	local hp = score:getHealths()
	score:update(2.1)
	t:eq(score.bonus, 0)
	score:update(math.huge)
	t:eq(score:getCombo(), 385)
	t:eq(score.bonus, 100)
	t:eq(score:getHealths(), hp + 0.25)
end

---@param t testing.T
function test.early_press_and_short_hold(t)
	local engine, score, input = play({{time = 2, end_time = 2.04, column = 1}})
	input(1.85, true)
	engine:setTime(1.96)
	t:eq(score:getCombo(), 0)
	input(2.04, false)
	t:eq(score:getLastJudge(), 2)
end

---@param t testing.T
function test.release_boundary(t)
	local _, score, input = play({{time = 2, end_time = 3, column = 1}})
	input(2, true)
	input(2.873, false)
	t:eq(score:getLastJudge(), 3)
end

---@param t testing.T
function test.broken_timeout_cannot_earn_max(t)
	local score = Score(8)
	score:load({notes_count = 1})
	score:longNoteStartHit({index = 1, delta_time = 0} --[[@as any]])
	score:longNoteFail({index = 1} --[[@as any]])
	score:didntReleased({index = 1, delta_time = 0} --[[@as any]])
	t:eq(score:getLastJudge(), 3)
end

return test
