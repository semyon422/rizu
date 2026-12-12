local TotalRating = require("sea.leaderboards.TotalRating")
local RatingCalc = require("sea.leaderboards.RatingCalc")
local erfunc = require("chart.scoring.erfunc")

local test = {}

---@param t testing.T
function test.accuracy(t)
	local tr = TotalRating()

	tr:calc({})

	local accuracy = erfunc.erf(0.032 / (tr.accuracy * math.sqrt(2)))

	t:eq(accuracy, 0.5)
end

---@param t testing.T
function test.sums_each_rating_on_its_own(t)
	local tr = TotalRating()
	tr.avg_count = 2
	---@type table[]
	local plays = {
		{accuracy = 0.01, rating = 4, rating_pp = 100, rating_rizu = 50, chartmeta_level = 10, difftable_level = 5, rating_speed = 40, rating_stamina = 40, rating_jacks = 40, rating_technical = 40},
		{accuracy = 0.01, rating = 2, rating_pp = 100, rating_rizu = 40, chartmeta_level = 6, difftable_level = 3, rating_speed = 20, rating_stamina = 20, rating_jacks = 20, rating_technical = 20},
		{accuracy = 0.01, rating = 9, rating_pp = 100, rating_rizu = 60, chartmeta_level = 90, difftable_level = 90},
	}
	tr:calc(plays --[[@as sea.Chartplayview[] ]])
	t:eq(tr.rating, 3)
	t:eq(tr.chartmeta_level, 8)
	t:eq(tr.difftable_level, 4)
	t:eq(tr.rating_pp, 100 + 95 + 100 * 0.95 ^ 2, "pp weighs every play, not only the averaged ones")
	-- Each skillset totals (40+20)/2 = 30; the Rizu total averages the four,
	-- not the plays' own rating_rizu (which would be (50+40)/2).
	t:eq(tr.rating_rizu, 30, "rizu averages the four skillset totals")
	t:eq(tr:get("rizu"), 30, "rizu is selectable as a rating calc")
	t:eq(RatingCalc:column("rizu"), "rating_rizu")
	t:eq(RatingCalc:postfix("rizu"), "rizu")
end

---@param t testing.T
function test.skillsets_average_each_columns_own_top_plays(t)
	local tr = TotalRating()
	tr.avg_count = 2
	-- Ordered as overall best first. Each skillset's own top 2 differs from
	-- that order, and plays missing a skillset count as zero for it.
	---@type table[]
	local plays = {
		{accuracy = 0.01, rating = 0, rating_pp = 0, rating_rizu = 0, chartmeta_level = 0, difftable_level = 0, rating_speed = 10, rating_jacks = 0, rating_technical = 6},
		{accuracy = 0.01, rating = 0, rating_pp = 0, rating_rizu = 0, chartmeta_level = 0, difftable_level = 0, rating_stamina = 12, rating_jacks = 8, rating_technical = 0},
		{accuracy = 0.01, rating = 0, rating_pp = 0, rating_rizu = 0, chartmeta_level = 0, difftable_level = 0, rating_speed = 8, rating_stamina = 4, rating_jacks = 8, rating_technical = 10},
	}
	tr:calc(plays --[[@as sea.Chartplayview[] ]])

	t:eq(tr.rating_speed, (10 + 8) / 2)
	t:eq(tr.rating_stamina, (12 + 4) / 2)
	t:eq(tr.rating_jacks, (8 + 8) / 2)
	t:eq(tr.rating_technical, (10 + 6) / 2)
	t:eq(tr.rating_rizu, (9 + 8 + 8 + 8) / 4, "rizu is the average of the skillset totals")
	-- The input order is the displayed score order: calc must not reorder it.
	t:eq(plays[1].rating_speed, 10)
	t:eq(plays[2].rating_stamina, 12)
	t:eq(plays[3].rating_speed, 8)

	local few = TotalRating()
	few.avg_count = 2
	---@type table[]
	local one_play = {{rating_speed = 10}}
	few:calcSkillsets(one_play --[[@as sea.Chartplayview[] ]])
	t:eq(few.rating_speed, 5, "missing plays count as zero")
	t:eq(few.rating_stamina, 0)
	t:eq(few.rating_rizu, 5 / 4, "a missing skillset drags the Rizu total down")

	-- A merged per-skillset pool can hold two plays of the same chart:
	-- only the chart's best play counts for a skillset.
	local merged = TotalRating()
	merged.avg_count = 2
	---@type table[]
	local merged_plays = {
		{hash = "a", index = 1, rating_speed = 10},
		{hash = "a", index = 1, rating_speed = 9},
		{hash = "b", index = 1, rating_speed = 8},
	}
	merged:calcSkillsets(merged_plays --[[@as sea.Chartplayview[] ]])
	t:eq(merged.rating_speed, (10 + 8) / 2)
end

return test
