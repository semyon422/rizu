local Objects = require("chart.format.osu.Objects")
local SliderSamples = require("rizu_osu.SliderSamples")
local Tracking = require("rizu_osu.Tracking")
local Stacking = require("rizu_osu.Stacking")
local Sliders = require("rizu_osu.Sliders")
local AimDecoder = require("chart.format.osu.AimDecoder")

local Preparation = {}

---@param chart chart.Chart
---@param replay_base rizu_osu.ReplayBase
---@return rizu.gameplay.Gameplay.Bounds
function Preparation.compute(chart, replay_base)
	assert(replay_base.rate >= 0.25 and replay_base.rate <= 4,
		"Aim prototype supports playback rates from 0.25x to 4x only.")
	local aim = chart
	local ok, err = AimDecoder.isSupported(aim)
	assert(ok, err)
	-- Session bounds only: do not run mania difficulty or persist this as a chartdiff.
	---@type chart.osu.AimObject[]
	local objects = Objects.get(aim, "osu")
	for _, object in ipairs(objects) do
		assert(replay_base.format ~= "rizu-aim-sliders-1" or object.kind ~= "spinner", "Incompatible pre-spinner Aim replay.")
		assert(replay_base.format ~= "rizu-aim-circles-1" or object.kind == "circle", "Incompatible circle-only Aim replay.")
	end
	---@type number
	local end_time = objects[#objects].time
	for _, object in ipairs(objects) do
		if object.kind == "spinner" then end_time = math.max(end_time, assert(object.end_time)) end
	end
	---@type boolean, {[integer]: rizu_osu.Slider}
	local prepared, sliders = pcall(Sliders.prepare, aim)
	assert(prepared, "Aim prototype: invalid slider geometry/timing: " .. tostring(sliders))
	SliderSamples.prepare(aim, sliders, chart.resources)
	Tracking.validateBudget(sliders)
	for _, slider in pairs(sliders) do
		end_time = math.max(end_time, slider.timing.end_time)
	end
	if aim.data.stack_leniency ~= nil then
		local ar = aim.data.approach_rate ---@type number
		local preempt = ar < 5 and 1.8 - 0.12 * ar or 1.2 - 0.15 * (ar - 5)
		Stacking.apply(aim, sliders, preempt, 54.4 - 4.48 * aim.data.circle_size)
	end
	return {
		mode = "osu", rate = replay_base.rate, inputmode = "1osu",
		start_time = objects[1].time, duration = end_time - objects[1].time,
	}
end

return Preparation
