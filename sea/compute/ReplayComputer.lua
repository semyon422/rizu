local class = require("class")
local digest = require("digest")
local valid = require("valid")
local TimingValuesFactory = require("sea.chart.TimingValuesFactory")
local EtternaV2 = require("sea.timings.stepmania.EtternaTimings_v2")
local LazerV2 = require("sea.timings.osumania.OsuManiaV2Timings_v2")
local LR2V2 = require("sea.timings.bmsrank.LunaticRaveTimings_v2")
local V4 = require("sea.timings.osumania.OsuManiaV1Timings_v4")
local TimingsDefiner = require("sea.timings.TimingsDefiner")
local ComputeContext = require("sea.compute.ComputeContext")
local ComputeRequest = require("sea.compute.ComputeRequest")
local ComputeResult = require("sea.compute.ComputeResult")
local ComputeFailure = require("sea.compute.ComputeFailure")
local ReplayBase = require("sea.replays.ReplayBase")
local ReplayLoader = require("sea.replays.ReplayLoader")

---@class sea.ReplayComputer
---@operator call: sea.ReplayComputer
local ReplayComputer = class()

---Replays of older versions keep the windows their version computed for the same timings, and are judged with them.
---@param timing_values sea.TimingValues
---@param timings sea.Timings
---@param subtimings sea.Subtimings?
---@return boolean
function ReplayComputer:isOlderPreset(timing_values, timings, subtimings)
	-- Several fractional ODs share one rounded preset, so compare the requested OD directly.
	if timings.name == "osuod" and (not subtimings or subtimings.data == 1) and V4:getTimingValues(timings.data):equals(timing_values) then
		return true
	end
	if timings.name == "osuod" and subtimings and subtimings.data == 2 then
		if LazerV2:getTimingValues(timings.data):equals(timing_values) then
			return true
		end
	end
	if timings.name == "bmsrank" and not subtimings and LR2V2:match(timing_values) then
		return true
	end
	if timings.name == "etternaj" and not subtimings and EtternaV2:match(timing_values) then
		return true
	end
	local t, st = TimingsDefiner:match(timing_values)
	return t ~= nil and t == timings and st == subtimings
end

---@param request sea.ComputeRequest
---@param clock (fun(): number)?
---@return sea.ComputeResult?
---@return sea.ComputeFailure?
---@return rizu.ScoreEngine? score_engine Of the replay, outside the result: the game stores its hits.
function ReplayComputer:computeNoCatch(request, clock)
	local ok, err = valid.format(ComputeRequest.validate(request))
	if not ok then
		return nil, ComputeFailure.permanent("invalid_request", err)
	end
	if digest.hash("md5", request.chart_data, true) ~= request.chartplay.hash then
		return nil, ComputeFailure.permanent("chart_hash_mismatch", "chart hash mismatch")
	end
	if digest.hash("md5", request.replay_data, true) ~= request.chartplay.replay_hash then
		return nil, ComputeFailure.permanent("replay_hash_mismatch", "replay hash mismatch")
	end

	clock = clock or os.clock
	local started = clock()
	local replay
	replay, err = ReplayLoader.load(request.replay_data)
	if not replay then
		return nil, ComputeFailure.permanent("invalid_replay", "load replay: " .. err)
	end
	local replay_load = clock() - started

	local chartplay = request.chartplay
	local equal
	equal, err = replay:equalsChartplayBase(chartplay)
	if not equal then
		return nil, ComputeFailure.permanent("replay_base_mismatch", "chartplay base of replay differs: " .. err)
	end
	equal, err = replay:equalsChartmetaKey(chartplay)
	if not equal then
		return nil, ComputeFailure.permanent("replay_chart_mismatch", "chartmeta key of replay differs: " .. err)
	end

	local ctx = ComputeContext()
	started = clock()
	local chart_chartmeta
	chart_chartmeta, err = ctx:fromFileData(request.chart_name, request.chart_data, chartplay.index)
	if not chart_chartmeta then
		return nil, ComputeFailure.permanent("invalid_chart", "from file data: " .. err)
	end
	local chart_parse = clock() - started
	local chartmeta = chart_chartmeta.chartmeta

	local timings = chartplay.timings or chartmeta.timings
	if not timings then
		return nil, ComputeFailure.permanent("missing_timings", "missing timings")
	end
	if timings.name ~= "arbitrary" then
		local timing_values = TimingValuesFactory:get(timings, chartplay.subtimings)
		if not timing_values then
			return nil, ComputeFailure.permanent("invalid_timings", "invalid timings-subtimings pair")
		elseif not timing_values:equals(replay.timing_values) and not self:isOlderPreset(replay.timing_values, timings, chartplay.subtimings) then
			return nil, ComputeFailure.permanent("timing_values_mismatch", "timing values differs")
		end
	end

	started = clock()
	local default_chartdiff
	if #chartplay.modifiers > 0 or chartplay.rate ~= 1 then
		default_chartdiff = ctx:computeBase(ReplayBase())
	end

	local chartdiff
	local chartplay_computed
	local replay_time = 0
	if chartplay.custom then
		chartdiff = request.chartdiff
	else
		ctx:applyModifierReorder(replay)
		chartdiff = ctx:computeBase(replay)
	end
	local difficulty = clock() - started

	if not chartplay.custom then
		started = clock()
		chartplay_computed, err = ctx:computeReplay(replay)
		if not chartplay_computed then
			return nil, ComputeFailure.permanent("invalid_replay_result", "compute replay: " .. err)
		end
		replay_time = clock() - started
	end

	---@type sea.ComputeResult
	local result = {
		version = request.version,
		chartmeta = chartmeta,
		chartdiff = chartdiff,
		default_chartdiff = default_chartdiff,
		chartplay_computed = chartplay_computed,
		timings = {
			replay_load = replay_load,
			chart_parse = chart_parse,
			difficulty = difficulty,
			replay = replay_time,
		},
	}

	ok, err = valid.format(ComputeResult.validate(result))
	if not ok then
		return nil, ComputeFailure.transient("invalid_result", err)
	end
	return result, nil, ctx.score_engine
end

---@param request sea.ComputeRequest
---@param clock (fun(): number)?
---@return sea.ComputeResult?
---@return sea.ComputeFailure?
---@return rizu.ScoreEngine? score_engine See computeNoCatch().
function ReplayComputer:compute(request, clock)
	local ok, result, failure, score_engine = xpcall(self.computeNoCatch, debug.traceback, self, request, clock)
	if not ok then
		return nil, ComputeFailure.transient("internal_error", tostring(result))
	end
	return result, failure, score_engine
end

return ReplayComputer
