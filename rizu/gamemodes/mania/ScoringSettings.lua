local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")
local Healths = require("sea.chart.Healths")
local Settings = require("rizu.config.Settings")
local Scoring = require("rizu.engine.scoring.Scoring")
local TimingSystems = require("rizu.engine.scoring.TimingSystems")
local chart_types = require("sea.chart.types")

local ScoringSettings = {}

local h = Settings.keys.healths
local gauges = {simple = h.osu_hp, etterna = h.etterna_life, lr2 = h.lr2_gauge, iidx = h.iidx_gauge}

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
	local name = settings:getChoice(h.system) --[[@as sea.HealthsName]]
	local key = gauges[name]
	if not key then return end
	local value = settings:getNumber(key)
	return Healths(name, name == "simple" and math.floor(value * 10 + 0.5) or value)
end

---@param base sea.ChartplayBase
---@return boolean ok
---@return string? err
function ScoringSettings.canCopyFromScore(base)
	local timing, gauge = base.timings, base.healths
	if gauge and (not gauges[gauge.name] or not gauge.data or not chart_types.healths(gauge)) then
		return false, "Unsupported score gauge"
	end
	if timing then
		if not TimingSystems.isSelectable(timing.name) or not timing.data or not chart_types.timings(timing) then
			return false, "Unsupported score timings"
		end
		local system = TimingSystems.get(timing.name)
		if not system:acceptsSubtimings(base.subtimings) then
			return false, "Unsupported score subtimings"
		end
		local range = system.range
		if range and (timing.data < range.min or timing.data > range.max) then
			return false, "Score timing value is out of range"
		end
	end
	return true
end

---Copy the recorded hit windows and gauge, keeping the player's accuracy preference.
---@param settings rizu.config.Config
---@param base sea.ChartplayBase
function ScoringSettings.copyFromScore(settings, base)
	local keys = Settings.keys
	local timing, gauge = base.timings, base.healths
	settings:setBoolean(keys.replay_base.auto_timings, not timing)
	settings:setBoolean(keys.replay_base.auto_healths, not gauge)
	if timing then
		settings:setChoice(keys.timings.system, timing.name)
		local key = keys.timings[timing.name]
		if key then settings:setNumber(key, timing.data) end
		if timing.name == "osuod" then
			settings:setNumber(keys.timings.osu_score_version, base.subtimings and base.subtimings.data or 1)
		end
	end
	if gauge then
		settings:setChoice(h.system, gauge.name)
		settings:setNumber(gauges[gauge.name], gauge.name == "simple" and gauge.data / 10 or gauge.data)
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
