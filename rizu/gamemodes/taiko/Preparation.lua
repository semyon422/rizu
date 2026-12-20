local Objects = require("chart.format.osu.Objects")

local Preparation = {}

---@param chart chart.Chart
---@param base rizu.gamemodes.taiko.ReplayBase
---@return rizu.gameplay.Gameplay.Bounds
function Preparation.compute(chart, base)
	assert(base.rate >= 0.25 and base.rate <= 4, "Taiko prototype: supported rates are 0.25x–4x.")
	-- The osu! decoder sets 120 BPM as the reference. Apply tempo and SV at each note head.
	local ctx = require("sea.compute.ComputeContext")()
	ctx.chart = chart
	ctx:swapVelocityType()
	---@type chart.osu.TaikoObject[]
	local objects = Objects.get(chart, "taiko")
	---@type number
	local ending = objects[1].time
	for _, object in ipairs(objects) do
		if object.end_time > ending then ending = object.end_time end
	end
	return {
		mode = "taiko", rate = base.rate, inputmode = "1taiko",
		start_time = objects[1].time, duration = ending - objects[1].time,
	}
end

return Preparation
