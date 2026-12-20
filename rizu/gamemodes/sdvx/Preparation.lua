local Objects = require("rizu.gamemodes.sdvx.Objects")
local Rules = require("rizu.gamemodes.sdvx.Rules")

local Preparation = {}

---@param chart chart.Chart
---@param base rizu.gamemodes.sdvx.ReplayBase
---@return rizu.gameplay.Gameplay.Bounds
function Preparation.compute(chart, base)
	assert(base.rate >= 0.25 and base.rate <= 4, "SDVX prototype: supported rates are 0.25x–4x.")
	local buttons, lasers = Objects.get(chart)
	Rules(chart) -- Validate bounded simulation before entering gameplay.
	---@type number, number
	local start, ending = math.huge, -math.huge
	for _, object in ipairs(buttons) do
		if object.time < start then start = object.time end
		if object.end_time > ending then ending = object.end_time end
	end
	for _, chain in ipairs(lasers) do
		---@type chart.ksm.SdvxLaserSegment[]
		local segments = chain.segments
		if segments[1].time < start then start = segments[1].time end
		if segments[#segments].end_time > ending then ending = segments[#segments].end_time end
	end
	return {
		mode = "sdvx", rate = base.rate, inputmode = tostring(chart.inputMode),
		start_time = start, duration = ending - start,
	}
end

return Preparation
