local class = require("class")
local erfunc = require("chart.scoring.erfunc")
local RatingCalc = require("sea.leaderboards.RatingCalc")

---@class sea.TotalRating
---@operator call: sea.TotalRating
---@field accuracy number
---@field rating number
---@field rating_pp number
---@field rating_rizu number
---@field rating_speed number
---@field rating_stamina number
---@field rating_jacks number
---@field rating_technical number
---@field chartmeta_level number
---@field difftable_level number
local TotalRating = class()

-- Average of the column's best values, one per chart: a merged per-skillset
-- pool can hold different plays of the same chart, only its best counts here.
---@param cpvs sea.Chartplayview[]
---@param column string
---@param avg_count integer
---@return number
local function avg_top(cpvs, column, avg_count)
	---@type {[string]: number}
	local per_chart = {}
	---@type number[]
	local values = {}

	for _, cp in ipairs(cpvs) do
		---@type number
		local value = cp[column] or 0
		if cp.hash then
			local key = cp.hash .. ":" .. cp.index
			if not per_chart[key] or value > per_chart[key] then
				per_chart[key] = value
			end
		else
			table.insert(values, value)
		end
	end

	for _, value in pairs(per_chart) do
		table.insert(values, value)
	end

	table.sort(values, function(a, b)
		return a > b
	end)

	local sum = 0
	for i = 1, math.min(avg_count, #values) do
		sum = sum + values[i]
	end
	return sum / avg_count
end

TotalRating.avg_count = 20

-- 50% = 0.047
TotalRating.start_accuracy = 0.032 / (erfunc.erfinv(0.5) * math.sqrt(2))

function TotalRating:new()
	self.accuracy = 0
	self.rating = 0
	self.rating_pp = 0
	self.rating_rizu = 0
	self.rating_speed = 0
	self.rating_stamina = 0
	self.rating_jacks = 0
	self.rating_technical = 0
	self.chartmeta_level = 0
	self.difftable_level = 0
end

---@param cpvs sea.Chartplayview[]
function TotalRating:calc(cpvs)
	self:new()

	local accuracy = self.accuracy
	local rating = self.rating
	local rating_pp = self.rating_pp
	local chartmeta_level = self.chartmeta_level
	local difftable_level = self.difftable_level

	local avg_count = self.avg_count
	local _avg_count = 0

	for i, cp in ipairs(cpvs) do
		if i <= avg_count then
			_avg_count = _avg_count + 1
			accuracy = accuracy + cp.accuracy
			rating = rating + cp.rating
			chartmeta_level = chartmeta_level + (cp.chartmeta_level or 0)
			difftable_level = difftable_level + (cp.difftable_level or 0)
		end
		rating_pp = rating_pp + cp.rating_pp * 0.95 ^ (i - 1)
	end

	local missing = avg_count - _avg_count
	if missing > 0 then
		accuracy = accuracy + missing * self.start_accuracy
	end

	self.accuracy = accuracy / avg_count
	self.rating = rating / avg_count
	self.rating_pp = rating_pp
	self.chartmeta_level = chartmeta_level / avg_count
	self.difftable_level = difftable_level / avg_count

	self:calcSkillsets(cpvs)
end

-- Each skillset averages its own best plays: a chart can be hard for speed
-- and rank low overall, so the overall top plays understate it. Callers that
-- need skillset plays outside the overall best must pass a wider pool, see
-- LeaderboardsRepo:getBestSkillsetChartplays. The input order is kept.
-- The Rizu total is the average of the four skillset totals, so a player
-- cannot rate high on one skillset alone; it is only as good as the pool
-- passed here, which for a Rizu total must be the per-skillset best plays.
---@param cpvs sea.Chartplayview[]
function TotalRating:calcSkillsets(cpvs)
	local avg_count = self.avg_count

	self.rating_speed = avg_top(cpvs, "rating_speed", avg_count)
	self.rating_stamina = avg_top(cpvs, "rating_stamina", avg_count)
	self.rating_jacks = avg_top(cpvs, "rating_jacks", avg_count)
	self.rating_technical = avg_top(cpvs, "rating_technical", avg_count)
	self.rating_rizu = (self.rating_speed + self.rating_stamina + self.rating_jacks + self.rating_technical) / 4
end

---@param rating_calc sea.RatingCalc
---@return number
function TotalRating:get(rating_calc)
	return self[RatingCalc:column(rating_calc)]
end

return TotalRating
