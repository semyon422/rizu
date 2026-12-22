local class = require("class")
local osu_pp = require("chart.scoring.osu_pp")
local rizu_play_rating = require("chart.scoring.rizu_play_rating")
local PatternDiffcalc = require("chart.difficulty.PatternDiffcalc")
local simplify_notechart = require("chart.transform.simplify_notechart")
local ChartplayComputed = require("sea.chart.ChartplayComputed")
local OsuManiaV1Score = require("rizu.engine.ScoreEngine.scores.OsuManiaV1Score")
local OsuManiaV2Score = require("rizu.engine.ScoreEngine.scores.OsuManiaV2Score")

---@class rizu.ChartplayComputedFactory
---@operator call: rizu.ChartplayComputedFactory
local ChartplayComputedFactory = class()

local note_types = {"tap", "hold", "laser"}

---@param chartdiff sea.Chartdiff
---@param score_engine rizu.ScoreEngine
---@return {[string]: number}
local function getSkillsetDifficulties(chartdiff, score_engine)
	local chart = score_engine.chart_info and score_engine.chart_info.chart
	if not chart then
		return {}
	end
	local notes = simplify_notechart(chart, note_types, chartdiff.rate)
	return PatternDiffcalc.skillsetDifficulties(notes, chartdiff.inputmode, chartdiff.rizu_diff)
end

---@param chartdiff sea.Chartdiff
---@param score_engine rizu.ScoreEngine
---@param chart_timings sea.Timings? The chart's own, whose OD the osu! PP takes.
function ChartplayComputedFactory:new(chartdiff, score_engine, chart_timings)
	self.chartdiff = chartdiff
	self.score_engine = score_engine
	self.chart_timings = chart_timings
end

function ChartplayComputedFactory:getChartplayComputed()
	local chartdiff = self.chartdiff
	local score_engine = self.score_engine

	local scores = score_engine.scores
	local judgesSource = assert(score_engine.judgesSource)

	local ns_score = scores.soundsphere:getScore()

	-- Each rating has its own system, whatever the play was judged with: scored here from the play's events.
	local timings = self.chart_timings
	local od = timings and timings.name == "osuod" and timings.data or 8
	local osu = score_engine:addScoreSystem(OsuManiaV1Score(od)) --[[@as rizu.OsuManiaV1Score]]
	local mania_v2 = score_engine:addScoreSystem(OsuManiaV2Score(8.5)) --[[@as rizu.OsuManiaV2Score]]

	local c = ChartplayComputed()
	c.pass = assert(score_engine.healthsSource):isPassed()
	c.judges = judgesSource:getJudges()
	c.accuracy = scores.soundsphere.accuracyAdjusted
	c.max_combo = assert(score_engine.comboSource):getMaxCombo()
	c.miss_count = scores.base.missCount
	c.not_perfect_count = judgesSource:getNotPerfect()
	c.rating = ns_score * chartdiff.enps_diff
	c.rating_pp = osu_pp.calc(osu:getAccuracy(), chartdiff.osu_diff, chartdiff.notes_count, od)
	local accuracy = mania_v2:getAccuracy()
	local skillsets = getSkillsetDifficulties(chartdiff, score_engine)
	c.rating_rizu = rizu_play_rating.rate(accuracy, chartdiff.rizu_diff)
	c.rating_speed = rizu_play_rating.rate(accuracy, skillsets.speed)
	c.rating_stamina = rizu_play_rating.rate(accuracy, skillsets.stamina)
	c.rating_jacks = rizu_play_rating.rate(accuracy, skillsets.jacks)
	c.rating_technical = rizu_play_rating.rate(accuracy, skillsets.technical)

	return c
end

return ChartplayComputedFactory
