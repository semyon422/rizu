local Objects = require("chart.format.osu.Objects")

local Preparation = {}

---@param chart chart.Chart
---@param base rizu.gamemodes.catch.ReplayBase
---@param chartmeta sea.Chartmeta
---@return rizu.gameplay.Gameplay.Bounds
function Preparation.compute(chart, base, chartmeta)
	assert(base.rate >= 0.25 and base.rate <= 4, "Catch prototype: supported rates are 0.25x–4x.")
	local catch = chart
	---@type chart.osu.CatchObject[]
	local objects = Objects.get(catch, "catch")
	assert(#objects > 0, "Catch prototype: empty chart.")
	assert(chartmeta.mode == "catch", "Catch preparation requires native Catch metadata.")
	return {
		mode = "catch", rate = base.rate, inputmode = "1fruits",
		start_time = objects[1].time, duration = objects[#objects].time - objects[1].time,
	}
end

return Preparation
