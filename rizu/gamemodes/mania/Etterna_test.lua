local Engine = require("rizu.gamemodes.mania.Engine")
local TestChartFactory = require("sea.chart.TestChartFactory")
local Timings = require("sea.chart.Timings")
local TimingValuesFactory = require("sea.chart.TimingValuesFactory")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local LogicInfo = require("rizu.gamemodes.mania.logic.LogicInfo")
local Subtimings = require("sea.chart.Subtimings")

local test = {}

---@param notes table[]
local function play(notes)
	local res = TestChartFactory():create("4key", notes)
	local engine = Engine()
	engine:setChart(res.chart, res.chartmeta, res.chartdiff)
	engine:load()
	engine:setAudioEnabled(false)
	local t = Timings("etternaj", 4)
	engine:setTimings(t)
	engine:setTimingValues(assert(TimingValuesFactory:get(t)))
	engine:setNearest(false)
	engine:setGlobalTime(0)
	engine:play()
	local function input(time, down)
		engine:setTime(time)
		engine:receive(VirtualInputEvent(1, down, 1))
	end
	return engine, engine.score_engine.judgesSource --[[@as rizu.EtternaJudges]], input
end

---@param t testing.T
function test.nearest_and_no_early_miss(t)
	local engine, score, input = play({{time = 2, column = 1}, {time = 2.2, column = 1}})
	input(1.81, true)
	input(1.82, false)
	t:eq(#engine.score_engine.events, 0)
	input(2.15, true)
	t:eq(engine.score_engine.events[1].index, 2)
	t:eq(score:getCombo(), 1)
	engine:setTime(2.181)
	t:eq(score:getCombo(), 0)
	t:eq(score.judge_counter.total, 2)
end

---@param t testing.T
function test.regrab_and_auto_finish(t)
	local engine, score, input = play({{time = 2, end_time = 3, column = 1}})
	input(2, true)
	t:eq(score:getCombo(), 1)
	input(2.2, false)
	input(2.44, true)
	engine:setTime(3)
	t:eq(score.holds_held, 1)
	t:eq(score:getCombo(), 1)
	t:eq(score.holds_let_go, 0)
end

---@param t testing.T
function test.drop_and_missed_head(t)
	local engine, score, input = play({{time = 2, end_time = 3, column = 1}, {time = 4, end_time = 5, column = 1}})
	input(2, true)
	input(2.25, false)
	engine:setTime(2.5)
	t:eq(score.holds_let_go, 1)
	t:eq(score:getCombo(), 1)
	engine:setTime(math.huge)
	t:eq(score.holds_missed, 1)
	t:eq(score:getCombo(), 0)
end

---@param t testing.T
function test.fallback(t)
	local engine = play({{time = 2, column = 1}})
	engine:setTimingValues(require("sea.timings.stepmania.EtternaTimings_v2"):getTimingValues(4))
	t:eq(engine.logic_info.rules, LogicInfo.rules)
	local od, version = Timings("osuod", 8), Subtimings("scorev", 2)
	engine:setTimings(od, version)
	engine:setTimingValues(require("sea.timings.osumania.OsuManiaV2Timings_v2"):getTimingValues(8))
	t:eq(engine.logic_info.rules, LogicInfo.rules)
end

return test
