local UserPage = require("sea.access.http.UserPage")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")

local test = {}

---@param ratings {speed: number, stamina: number, jacks: number, technical: number}
---@param has_lb_user boolean?
---@param skillset_ratings {speed: number, stamina: number, jacks: number, technical: number}?
---@return sea.UserPage, {best_calls: integer, skillset_calls: integer}
local function make_page(ratings, has_lb_user, skillset_ratings)
	local lb = Leaderboard()
	lb.id = 1

	local lb_user = LeaderboardUser()
	lb_user.total_accuracy = 0.01

	---@type any[]
	local chartplayviews = {}
	for i = 1, 20 do
		chartplayviews[i] = {
			accuracy = 0.01,
			rating = 25,
			rating_pp = 0,
			rating_rizu = 0,
			rating_speed = ratings.speed,
			rating_stamina = ratings.stamina,
			rating_jacks = ratings.jacks,
			rating_technical = ratings.technical,
			chartmeta_level = 0,
			difftable_level = 0,
		}
	end

	---@type any[]
	local skillset_chartplayviews = {}
	local sr = skillset_ratings or ratings
	for i = 1, 20 do
		skillset_chartplayviews[i] = {
			accuracy = 0.01,
			rating = 25,
			rating_pp = 0,
			rating_rizu = 0,
			rating_speed = sr.speed,
			rating_stamina = sr.stamina,
			rating_jacks = sr.jacks,
			rating_technical = sr.technical,
			chartmeta_level = 0,
			difftable_level = 0,
		}
	end

	local state = {best_calls = 0, skillset_calls = 0}
	local leaderboards = {
		getLeaderboard = function(_, _)
			return lb
		end,
		getLeaderboardUser = function(_, _)
			if has_lb_user == false then
				return nil
			end
			return lb_user
		end,
		getBestChartplaysFull = function(_, _)
			state.best_calls = state.best_calls + 1
			return chartplayviews
		end,
		getBestSkillsetChartplays = function(_, _)
			state.skillset_calls = state.skillset_calls + 1
			return skillset_chartplayviews
		end,
	}

	local page = UserPage(
		nil --[[@as any]],
		nil --[[@as any]],
		nil --[[@as any]],
		leaderboards --[[@as any]],
		nil --[[@as any]]
	)

	return page, state
end

---@param t testing.T
function test.skillsets_reuse_best_chartplays_fetch(t)
	local page, state = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})

	page:getSkillsets(1)
	page:getSkillsets(1)

	-- The best plays are fetched from the DB once and reused, e.g. by getScores.
	t:eq(state.best_calls, 1)
	t:eq(state.skillset_calls, 1)
end

---@param t testing.T
function test.skillsets_come_from_per_skillset_best_plays(t)
	-- The overall best plays have no speed, the per-skillset best plays do:
	-- the radar must show the per-skillset plays.
	local page = make_page(
		{speed = 0, stamina = 10, jacks = 10, technical = 10},
		nil,
		{speed = 22.5, stamina = 10, jacks = 10, technical = 10}
	)
	local skillsets = assert(page:getSkillsets(1))

	t:eq(skillsets.rows[2].value, "22.50")
	t:eq(skillsets.rows[3].value, "10.00")
end

---@param t testing.T
function test.skillsets_include_accuracy_and_all_skillsets(t)
	local page = make_page({speed = 22.5, stamina = 36, jacks = 9, technical = 31.5})
	local skillsets = assert(page:getSkillsets(1))

	t:eq(#skillsets.rows, 5)
	t:eq(skillsets.rows[1].label, "Accuracy")
	-- total_accuracy 0.01 normalizes to ~99.86%.
	t:aeq(skillsets.rows[1].fraction, 0.9986, 0.001)
	t:eq(skillsets.rows[1].value, "99.86%")

	t:tdeq({
		skillsets.rows[2].label,
		skillsets.rows[2].value,
		skillsets.rows[3].label,
		skillsets.rows[3].value,
		skillsets.rows[4].label,
		skillsets.rows[4].value,
		skillsets.rows[5].label,
		skillsets.rows[5].value,
	}, {
		"Speed", "22.50",
		"Stamina", "36.00",
		"Jacks", "9.000",
		"Technical", "31.50",
	})
	-- Skillsets are scaled 0-45: 22.5/45 = 0.5, 31.5/45 = 0.7.
	t:aeq(skillsets.rows[2].fraction, 0.5, 0.000001)
	t:aeq(skillsets.rows[5].fraction, 0.7, 0.000001)

	-- Radar points are on screen, accuracy at the top and speed to the right.
	t:aeq(skillsets.rows[1].x, 120, 0.11)
	t:lt(skillsets.rows[1].y, 100)
	t:lt(100, skillsets.rows[2].x)
	t:lt(skillsets.rows[2].y, 100)
	t:ne(skillsets.points:find(",", 1, true), nil)
	t:ne(skillsets.outer_points:find(",", 1, true), nil)
	t:ne(skillsets.mid_points:find(",", 1, true), nil)
end

---@param t testing.T
function test.skillsets_shown_with_zero_skillsets(t)
	for _, ratings in ipairs({
		{speed = 0, stamina = 10, jacks = 10, technical = 10},
		{speed = 10, stamina = 0, jacks = 10, technical = 10},
		{speed = 10, stamina = 10, jacks = 0, technical = 10},
		{speed = 10, stamina = 10, jacks = 10, technical = 0},
		{speed = 0, stamina = 0, jacks = 0, technical = 0},
	}) do
		local page = make_page(ratings)
		local skillsets = assert(page:getSkillsets(1))

		t:eq(#skillsets.rows, 5)
	end

	local page = make_page({speed = 0, stamina = 0, jacks = 0, technical = 0})
	local skillsets = assert(page:getSkillsets(1))

	t:eq(skillsets.rows[2].value, "0")
	t:eq(skillsets.rows[2].fraction, 0)
end

---@param t testing.T
function test.skillsets_shown_without_leaderboard_user(t)
	local page = make_page({speed = 10, stamina = 10, jacks = 10, technical = 10}, false)
	local skillsets = assert(page:getSkillsets(1))

	t:eq(#skillsets.rows, 5)
	t:eq(skillsets.rows[1].value, "0.00%")
	t:eq(skillsets.rows[1].fraction, 0)
	t:eq(skillsets.rows[2].value, "0")
	t:eq(skillsets.rows[2].fraction, 0)
end

---@param t testing.T
function test.total_rating_and_top_play_reuse_best_chartplays(t)
	local page, state = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})
	local lb = assert(page.leaderboards:getLeaderboard(1))

	local total_rating = page:getTotalRating(lb, 1)
	-- 20 plays averaging rating 25 over avg_count 20.
	t:aeq(total_rating.rating, 25, 0.000001)
	t:eq(page:getTopPlayRating(lb, 1), "25.00")

	-- Total rating and top play read the cached best plays.
	t:eq(state.best_calls, 1)
end

---@param t testing.T
function test.total_rating_rizu_averages_skillset_totals(t)
	local page, state = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})
	local lb = assert(page.leaderboards:getLeaderboard(1))
	lb.rating_calc = "rizu"

	local total_rating = page:getTotalRating(lb, 1)
	t:eq(total_rating:get("rizu"), (20 + 10 + 5 + 2.5) / 4, "the displayed Rizu total is the skillset average, like the stored one")
	t:eq(state.skillset_calls, 1, "the per-skillset pool is fetched once")
end

---@param t testing.T
function test.skillsets_clamp_fractions_to_one(t)
	local page = make_page({speed = 90, stamina = 10, jacks = 10, technical = 10})
	local skillsets = assert(page:getSkillsets(1))

	t:eq(skillsets.rows[2].value, "90.00")
	-- 90 is above the 45 cap, so the bar/radar fraction saturates at 1.
	t:eq(skillsets.rows[2].fraction, 1)
end

return test
