local Engine = require("rizu.gamemodes.mania.Engine")
local TestChartFactory = require("sea.chart.TestChartFactory")
local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")
local TimingValuesFactory = require("sea.chart.TimingValuesFactory")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

local test = {}

---@param timings sea.Timings
---@param notes table[]?
local function play(timings, notes)
	local res = TestChartFactory():create("4key", notes or {{time = 2, end_time = 3, column = 1}})
	local engine = Engine()
	local version = timings.name == "osuod" and Subtimings("scorev", 2) or nil
	engine:setChart(res.chart, res.chartmeta, res.chartdiff)
	engine:load()
	engine:setAudioEnabled(false)
	engine:setTimings(timings, version)
	engine:setTimingValues(assert(TimingValuesFactory:get(timings, version)))
	engine:setGlobalTime(0)
	engine:play()
	local function input(time, down)
		engine:setTime(time)
		engine:receive(VirtualInputEvent(1, down, 1))
	end
	return engine, assert(engine.score_engine.judgesSource), assert(engine.score_engine.comboSource), input
end

---@param t testing.T
function test.lazer_lock(t)
	local notes = {{time = 2, column = 1}, {time = 2.1, column = 1}}
	local engine, _, _, input = play(Timings("osuod", 8), notes)
	input(2.08, true)
	t:eq(engine.score_engine.events[1].index, 1)
	local other, judges, combo, press = play(Timings("osuod", 8), notes)
	press(2.1, true)
	t:eq(other.score_engine.events[1].new_state, "missed")
	t:eq(judges:getJudges()[1], 1)
	t:eq(judges:getJudges()[6], 1)
	t:eq(combo:getCombo(), 1)
end

---@param t testing.T
function test.lazer_release_and_recovery(t)
	local _, judges, combo, input = play(Timings("osuod", 8))
	input(2.12, true)
	input(3.18, false)
	t:eq(judges:getJudges()[5], 2)
	t:eq(combo:getCombo(), 2)
	local _, recovered, streak, press = play(Timings("osuod", 8))
	press(2, true)
	press(2.5, false)
	t:eq(streak:getCombo(), 0)
	press(2.9, true)
	press(3, false)
	t:eq(recovered:getJudges()[5], 1)
	t:eq(streak:getCombo(), 1)
end

---@param t testing.T
function test.lr2_empty_poor_and_held_tail(t)
	local engine, judges, combo, input = play(Timings("bmsrank", 2))
	input(1.5, true)
	input(1.6, false)
	t:eq(judges:getJudges()[5], 1)
	input(2, true)
	t:eq(combo:getCombo(), 0)
	engine:setTime(3.01)
	t:eq(combo:getCombo(), 1)
	t:eq(judges:getJudges()[1], 1)
end

---@param t testing.T
function test.lr2_bad_retries_next_note(t)
	local _, judges, combo, input = play(Timings("bmsrank", 2), {{time = 2, column = 1}, {time = 2.15, column = 1}})
	input(2.15, true)
	t:eq(judges:getJudges()[4], 1)
	t:eq(judges:getJudges()[1], 1)
	t:eq(combo:getCombo(), 1)
end

---@param t testing.T
function test.lr2_rank_limits(t)
	local engine, judges, _, input = play(Timings("bmsrank", 1))
	input(2.07, true)
	engine:setTime(3)
	t:eq(judges:getJudges()[5], 1)
	local _, normal, _, press = play(Timings("bmsrank", 2))
	press(2.07, true)
	press(2.88, false)
	t:eq(normal:getJudges()[4], 1)
end

---@param t testing.T
function test.quaver_missed_head(t)
	local engine, judges, _, input = play(Timings("quaver"))
	input(1.8, true)
	input(1.81, false)
	t:eq(#engine.score_engine.events, 0)
	input(1.85, true)
	t:eq(judges:getJudges()[6], 2)
	engine:setTime(math.huge)
	t:eq(judges:getJudges()[6], 2)
end

---@param t testing.T
function test.quaver_release(t)
	local engine, judges, combo, input = play(Timings("quaver"))
	input(2, true)
	engine:setTime(3.191)
	t:eq(judges:getJudges()[4], 1)
	t:eq(combo:getCombo(), 2)
	local _, dropped, streak, press = play(Timings("quaver"))
	press(2, true)
	press(2.8, false)
	t:eq(dropped:getJudges()[6], 1)
	t:eq(streak:getCombo(), 0)
end

---@param t testing.T
function test.iidx_charge_notes(t)
	local engine, judges, _, input = play(Timings("iidx"))
	input(2, true)
	engine:setTime(3.12)
	t:eq(judges:getJudges()[4], 1)
	local _, bad, _, press = play(Timings("iidx"))
	press(2.15, true)
	press(3, false)
	t:eq(bad:getJudges()[4], 1)
	t:eq(bad:getJudges()[1], 0)
end

---@param t testing.T
function test.lazer_half_millisecond_windows(t)
	local _, judges, _, input = play(Timings("osuod", 9))
	input(2.015, true)
	input(3.023, false)
	t:eq(judges:getJudges()[1], 2)
end

---@param t testing.T
function test.legacy_windows_keep_default_rules(t)
	local engine = play(Timings("quaver"))
	local default = require("rizu.gamemodes.mania.logic.LogicInfo").rules
	engine:setTimingValues(require("sea.timings.quaver.QuaverTimings_v1"):getTimingValues())
	t:eq(engine.logic_info.rules, default)
	engine:setTimings(Timings("bmsrank", 2))
	engine:setTimingValues(require("sea.timings.bmsrank.LunaticRaveTimings_v2"):getTimingValues())
	t:eq(engine.logic_info.rules, default)
	engine:setTimings(Timings("iidx"))
	engine:setTimingValues(require("sea.timings.iidx.IidxTimings_v1"):getTimingValues())
	t:eq(engine.logic_info.rules, default)
end

---@param t testing.T
function test.inclusive_release_limits(t)
	for _, case in ipairs({
		{Timings("bmsrank", 2), 2.9, 1, 1},
		{Timings("iidx"), 3.11667, 1, 2},
		{Timings("quaver"), 2.8095, 4, 1},
		{Timings("quaver"), 3.0645, 2, 1},
		{Timings("osuod", 8), 3.19125, 5, 1},
	}) do
		local _, judges, _, input = play(case[1])
		input(2, true)
		input(case[2], false)
		t:eq(judges:getJudges()[case[3]], case[4])
	end
end

return test
