local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")
local Healths = require("sea.chart.Healths")
local Settings = require("rizu.config.Settings")
local Scoring = require("rizu.engine.scoring.Scoring")
local TimingSystems = require("rizu.engine.scoring.TimingSystems")

local ScoringSettings = {}

---Sets how a mania play of this chart is judged: the picked timings or the chart's own, and the picked gauge.
---@param settings rizu.config.Config
---@param base sea.ReplayBase
---@param chartmeta sea.Chartmeta
function ScoringSettings.applyChart(settings, base, chartmeta)
	local picked = ScoringSettings.getPickedTimings(settings)
	local scoring = picked or Scoring(TimingSystems.getAuto(chartmeta.timings, chartmeta.format))
	-- Timings of the chart itself are not repeated in the replay.
	base.timings = (picked or not chartmeta.timings) and scoring.timings or nil
	base.subtimings = scoring.subtimings
	base.healths = ScoringSettings.getPickedHealths(settings)
	base.timing_values = assert(scoring:getTimingValues())
	base.nearest = scoring:isNearest()
end

---@param settings rizu.config.Config
---@param k {system: string, osuod: string, etternaj: string, bmsrank: string, osu_score_version: string}
---@return rizu.engine.scoring.Scoring
local function getScoring(settings, k)
	local name = settings:getChoice(k.system) --[[@as sea.TimingsName]]
	local value_key = k[name] ---@type string?
	local value = value_key and settings:getNumber(value_key) or nil
	local subtimings ---@type sea.Subtimings?
	if name == "osuod" then
		-- Slider arithmetic leaves values such as 7.7 just off the exact tenth Timings requires.
		value = math.floor(value * 10 + 0.5) / 10
		subtimings = Subtimings("scorev", settings:getNumber(k.osu_score_version))
	end
	return Scoring(Timings(name, value), subtimings)
end

---The hit windows picked in the play config, nil while auto timings are on.
---@param settings rizu.config.Config
---@return rizu.engine.scoring.Scoring?
function ScoringSettings.getPickedTimings(settings)
	if not settings:getBoolean(Settings.keys.replay_base.auto_timings) then
		return getScoring(settings, Settings.keys.timings)
	end
end

---The system picked to count the accuracy, judges and score. Nil while auto accuracy is on, then the
---timings' own systems count them.
---@param settings rizu.config.Config
---@return rizu.engine.scoring.Scoring?
function ScoringSettings.getPickedAccuracy(settings)
	if not settings:getBoolean(Settings.keys.replay_base.auto_accuracy) then
		return getScoring(settings, Settings.keys.accuracy)
	end
end

---The gauge picked in the play config, whatever the timings. Nil while auto healths are on, then the
---timings' own gauge is used with the chart's HP.
---@param settings rizu.config.Config
---@return sea.Healths?
function ScoringSettings.getPickedHealths(settings)
	local keys = Settings.keys
	if settings:getBoolean(keys.replay_base.auto_healths) then
		return
	end
	local h = keys.healths
	local name = settings:getChoice(h.system) --[[@as sea.HealthsName]]
	if name == "simple" then
		return Healths("simple", math.floor(settings:getNumber(h.osu_hp) * 10 + 0.5))
	elseif name == "etterna" then
		return Healths("etterna", settings:getNumber(h.etterna_life))
	elseif name == "lr2" then
		return Healths("lr2", settings:getNumber(h.lr2_gauge))
	elseif name == "iidx" then
		return Healths("iidx", settings:getNumber(h.iidx_gauge))
	end
end

---What counts the accuracy of a chart's plays: the picked accuracy system, else the system that judges them.
---@param settings rizu.config.Config
---@param chart_timings sea.Timings?
---@param format sea.ChartFormat
---@return rizu.engine.scoring.Scoring
function ScoringSettings.getAccuracyScoring(settings, chart_timings, format)
	return ScoringSettings.getPickedAccuracy(settings)
		or ScoringSettings.getPickedTimings(settings)
		or Scoring(TimingSystems.getAuto(chart_timings, format))
end

return ScoringSettings
