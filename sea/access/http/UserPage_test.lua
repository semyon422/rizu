local UserPage = require("sea.access.http.UserPage")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")

local test = {}

---@param ratings {speed: number, stamina: number, jacks: number, technical: number}
---@param skillset_ratings {speed: number, stamina: number, jacks: number, technical: number}?
---@return any[], any[]
local function make_views(ratings, skillset_ratings)
	---@type any[]
	local chartplayviews = {}
	for i = 1, 20 do
		chartplayviews[i] = {
			accuracy = 0.01,
			rating = 25,
			rating_pp = 0,
			rating_rizu = 30,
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

	return chartplayviews, skillset_chartplayviews
end

---@param ratings {speed: number, stamina: number, jacks: number, technical: number}
---@param has_lb_user boolean?
---@param skillset_ratings {speed: number, stamina: number, jacks: number, technical: number}?
---@param other {id: integer, ratings: {speed: number, stamina: number, jacks: number, technical: number}, skillset_ratings: {speed: number, stamina: number, jacks: number, technical: number}?, total_accuracy: number?, has_lb_user: boolean?}?
---@return sea.UserPage, {best_calls: integer, skillset_calls: integer, best_lb_ids: integer[], skillset_lb_ids: integer[], lb_user_lb_ids: integer[]}, sea.Leaderboard, sea.Leaderboard?
local function make_page(ratings, has_lb_user, skillset_ratings, other)
	local lb = Leaderboard()
	lb.id = 1

	local lb_user = LeaderboardUser()
	lb_user.total_accuracy = 0.01

	local chartplayviews, skillset_chartplayviews = make_views(ratings, skillset_ratings)

	---@type {[integer]: sea.Leaderboard}
	local lbs = {[1] = lb}
	---@type {[integer]: sea.LeaderboardUser}
	local lb_users = {[1] = lb_user}
	---@type {[integer]: any[]}
	local best_by_lb = {[1] = chartplayviews}
	---@type {[integer]: any[]}
	local skillset_by_lb = {[1] = skillset_chartplayviews}

	---@type sea.Leaderboard?
	local other_lb

	if other then
		other_lb = Leaderboard()
		other_lb.id = other.id
		lbs[other.id] = other_lb

		if other.has_lb_user ~= false then
			local other_lb_user = LeaderboardUser()
			other_lb_user.total_accuracy = other.total_accuracy or 0.01
			lb_users[other.id] = other_lb_user
		end

		local other_best, other_skillset = make_views(other.ratings, other.skillset_ratings)
		best_by_lb[other.id] = other_best
		skillset_by_lb[other.id] = other_skillset
	end

	local state = {best_calls = 0, skillset_calls = 0, best_lb_ids = {}, skillset_lb_ids = {}, lb_user_lb_ids = {}}
	local leaderboards = {
		getLeaderboard = function(_, id)
			return lbs[id]
		end,
		getLeaderboardUser = function(_, lb_id)
			table.insert(state.lb_user_lb_ids, lb_id)
			if has_lb_user == false then
				return nil
			end
			return lb_users[lb_id]
		end,
		getBestChartplaysFull = function(_, lb_)
			state.best_calls = state.best_calls + 1
			table.insert(state.best_lb_ids, lb_.id)
			return best_by_lb[lb_.id] or chartplayviews
		end,
		getBestSkillsetRatings = function(_, lb_)
			state.skillset_calls = state.skillset_calls + 1
			table.insert(state.skillset_lb_ids, lb_.id)
			return skillset_by_lb[lb_.id] or skillset_chartplayviews
		end,
	}

	local page = UserPage(
		nil --[[@as any]],
		nil --[[@as any]],
		nil --[[@as any]],
		leaderboards --[[@as any]]
	)

	return page, state, lb, other_lb
end

---@param t testing.T
function test.skillsets_reuse_best_chartplays_fetch(t)
	local page, state, lb = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})

	page:getSkillsets(lb, 1)
	page:getSkillsets(lb, 1)

	-- The best plays are fetched from the DB once and reused, e.g. by getScores.
	t:eq(state.best_calls, 1)
	t:eq(state.skillset_calls, 1)
end

---@param t testing.T
function test.skillsets_come_from_per_skillset_best_plays(t)
	-- The overall best plays have no speed, the per-skillset best plays do:
	-- the radar must show the per-skillset plays.
	local page, _, lb = make_page(
		{speed = 0, stamina = 10, jacks = 10, technical = 10},
		nil,
		{speed = 22.5, stamina = 10, jacks = 10, technical = 10}
	)
	local skillsets = assert(page:getSkillsets(lb, 1))

	t:eq(skillsets.rows[2].value, "22.50")
	t:eq(skillsets.rows[3].value, "10.00")
end

---@param t testing.T
function test.skillsets_include_accuracy_and_all_skillsets(t)
	local page, _, lb = make_page({speed = 22.5, stamina = 36, jacks = 9, technical = 31.5})
	local skillsets = assert(page:getSkillsets(lb, 1))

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

	-- Bars are relative to the strongest skillset (stamina 36/45 = 0.8):
	-- speed 0.5/0.8, technical 0.7/0.8. Accuracy keeps its own fraction.
	t:aeq(skillsets.rows[1].bar_fraction, skillsets.rows[1].fraction, 0.000001)
	t:aeq(skillsets.rows[2].bar_fraction, 0.625, 0.000001)
	t:aeq(skillsets.rows[3].bar_fraction, 1, 0.000001)
	t:aeq(skillsets.rows[4].bar_fraction, 0.25, 0.000001)
	t:aeq(skillsets.rows[5].bar_fraction, 0.875, 0.000001)

	-- Radar points are on screen, accuracy at the top and speed to the right.
	t:aeq(skillsets.rows[1].x, 120, 0.11)
	t:lt(skillsets.rows[1].y, 100)
	t:lt(100, skillsets.rows[2].x)
	t:lt(skillsets.rows[2].y, 100)
	t:ne(skillsets.points:find(",", 1, true), nil)
	t:ne(skillsets.outer_points:find(",", 1, true), nil)
	t:ne(skillsets.mid_points:find(",", 1, true), nil)
	t:ne(skillsets.inner_points:find(",", 1, true), nil)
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
		local page, _, lb = make_page(ratings)
		local skillsets = assert(page:getSkillsets(lb, 1))

		t:eq(#skillsets.rows, 5)
	end

	local page, _, lb = make_page({speed = 0, stamina = 0, jacks = 0, technical = 0})
	local skillsets = assert(page:getSkillsets(lb, 1))

	t:eq(skillsets.rows[2].value, "0")
	t:eq(skillsets.rows[2].fraction, 0)
	t:eq(skillsets.rows[2].bar_fraction, 0)
end

---@param t testing.T
function test.skillsets_shown_without_leaderboard_user(t)
	local page, _, lb = make_page({speed = 10, stamina = 10, jacks = 10, technical = 10}, false)
	local skillsets = assert(page:getSkillsets(lb, 1))

	t:eq(#skillsets.rows, 5)
	t:eq(skillsets.rows[1].value, "0.00%")
	t:eq(skillsets.rows[1].fraction, 0)
	t:eq(skillsets.rows[1].bar_fraction, 0)
	t:eq(skillsets.rows[2].value, "0")
	t:eq(skillsets.rows[2].fraction, 0)
	t:eq(skillsets.rows[2].bar_fraction, 0)
end

---@param t testing.T
function test.total_rating_reuses_best_chartplays(t)
	local page, state = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})
	local lb = assert(page.leaderboards:getLeaderboard(1))

	local _, total_rating = page:getLeaderboardTotalRating(lb, 1)
	-- 20 plays averaging rating 25 over avg_count 20.
	t:aeq(total_rating.rating, 25, 0.000001)

	t:eq(state.best_calls, 1)
end

---@param t testing.T
function test.play_time_hours_floor_to_whole_hours(t)
	local page = make_page({speed = 0, stamina = 0, jacks = 0, technical = 0})
	t:eq(page:formatPlayTimeHours(0), "0h")
	t:eq(page:formatPlayTimeHours(3599), "0h")
	t:eq(page:formatPlayTimeHours(3600), "1h")
	t:eq(page:formatPlayTimeHours(90061), "25h")
end

---@param t testing.T
function test.top_percent_from_rank_and_player_count(t)
	local page = make_page({speed = 0, stamina = 0, jacks = 0, technical = 0})
	t:eq(page:formatTopPercent(1, 1000), "0.10%")
	t:eq(page:formatTopPercent(50, 1000), "5.00%")
	t:eq(page:formatTopPercent(1000, 1000), "100.00%")
	t:eq(page:formatTopPercent(1500, 1000), "100.00%")
	t:eq(page:formatTopPercent(1, 200000), "<0.01%")
	t:eq(page:formatTopPercent(nil, 1000), "?")
	t:eq(page:formatTopPercent(0, 1000), "?")
	t:eq(page:formatTopPercent(1, 0), "?")
	t:eq(page:formatTopPercent(1, nil), "?")
	t:aeq(page:getTopPercent(50, 1000), 5, 0.000001)
	t:aeq(page:getTopPercent(1500, 1000), 100, 0.000001)
	t:eq(page:getTopPercent(nil, 1000), nil)
end

---@param t testing.T
function test.scores_keep_existing_html_formatting(t)
	local page, _, lb = make_page({speed = 0, stamina = 0, jacks = 0, technical = 0})
	page.userScores = {
		getScores = function()
			return {{
				rating = 1.26,
				rating_calc = "pp",
				norm_accuracy = 0.99,
				created_at = os.time(),
				grade = "S",
				mods = {const = true, tap_only = true, modifiers = {}},
				chartmeta = {artist = "Artist", title = "Song", name = "Insane", creator = "Mapper"},
				chartdiff = {inputmode = "4key", rate = 1.5},
			}}
		end,
	} --[[@as any]]
	lb.rating_calc = "pp"

	local score = page:getScores(lb, 1, "top")[1]
	t:eq(score.rating, 1)
	t:eq(score.rating_postfix, "PP")
	t:eq(score.song_name, "Artist - Song")
	t:eq(score.chart_name, "[4K] Insane by Mapper")
	t:eq(score.mods_line, "1.5X CONST TAP ")
end

---@param t testing.T
function test.total_rating_rizu_combines_overall_and_skillsets(t)
	local page, state = make_page({speed = 20, stamina = 10, jacks = 5, technical = 2.5})
	local lb = assert(page.leaderboards:getLeaderboard(1))
	lb.rating_calc = "rizu"
	local entry = assert(page.leaderboards:getLeaderboardUser(lb.id, 1))
	entry.rating_speed = 99 -- An incomplete cache must be recomputed as a whole.

	local _, total_rating = page:getLeaderboardTotalRating(lb, 1)
	t:eq(total_rating:get("rizu"), (30 + (20 + 10 + 5 + 2.5) / 4) / 2)
	t:eq(state.skillset_calls, 1, "the per-skillset pool is fetched once")
end

---@param t testing.T
function test.rizu_profile_reuses_cached_skillsets(t)
	local page, state, lb = make_page({speed = 10, stamina = 10, jacks = 10, technical = 10})
	lb.rating_calc = "rizu"
	local entry = assert(page.leaderboards:getLeaderboardUser(lb.id, 1))
	entry.total_rating = 25
	entry.rating_speed = 22
	entry.rating_stamina = 12
	entry.rating_jacks = 15
	entry.rating_technical = 18
	local _, total_rating = page:getLeaderboardTotalRating(lb, 1)
	t:eq(total_rating:get("rizu"), 25)
	t:eq(page:getSkillsets(lb, 1).rows[2].value, "22.00")
	t:eq(#state.lb_user_lb_ids, 2, "one fixture lookup and one shared profile lookup")
	t:eq(state.skillset_calls, 0)
	t:eq(state.best_calls, 0)
end

---@param t testing.T
function test.skillsets_clamp_fractions_to_one(t)
	local page, _, lb = make_page({speed = 90, stamina = 10, jacks = 10, technical = 10})
	local skillsets = assert(page:getSkillsets(lb, 1))

	t:eq(skillsets.rows[2].value, "90.00")
	-- 90 is above the 45 cap, so the bar/radar fraction saturates at 1.
	t:eq(skillsets.rows[2].fraction, 1)
end

---@param t testing.T
function test.skillsets_use_selected_leaderboard(t)
	local page, state, lb, other_lb = make_page(
		{speed = 10, stamina = 10, jacks = 10, technical = 10},
		nil,
		nil,
		{
			id = 2,
			ratings = {speed = 0, stamina = 0, jacks = 0, technical = 0},
			skillset_ratings = {speed = 22.5, stamina = 36, jacks = 9, technical = 31.5},
			total_accuracy = 0.02,
		}
	)
	other_lb = assert(other_lb)

	local main_skillsets = assert(page:getSkillsets(lb, 1))
	t:eq(main_skillsets.rows[2].value, "10.00")
	t:eq(main_skillsets.rows[1].value, "99.86%")

	-- The radar must follow the selected leaderboard, not the main one:
	-- skillsets from its per-skillset pool, accuracy from its leaderboard user.
	local skillsets = assert(page:getSkillsets(other_lb, 1))
	t:tdeq(state.lb_user_lb_ids, {1, 2})
	t:tdeq(state.best_lb_ids, {1, 2})
	t:tdeq(state.skillset_lb_ids, {1, 2})
	t:ne(skillsets.rows[1].value, "99.86%")
	t:eq(skillsets.rows[2].value, "22.50")
	t:eq(skillsets.rows[3].value, "36.00")
	t:eq(skillsets.rows[4].value, "9.000")
	t:eq(skillsets.rows[5].value, "31.50")

	-- Re-selecting the same leaderboard reuses its cached plays.
	page:getSkillsets(other_lb, 1)
	t:eq(state.best_calls, 2)
	t:eq(state.skillset_calls, 2)
end

---@param t testing.T
function test.skillsets_zero_without_entry_on_selected_leaderboard(t)
	local page, _, lb, other_lb = make_page(
		{speed = 10, stamina = 10, jacks = 10, technical = 10},
		nil,
		nil,
		{
			id = 2,
			ratings = {speed = 20, stamina = 20, jacks = 20, technical = 20},
			has_lb_user = false,
		}
	)
	other_lb = assert(other_lb)

	t:eq(assert(page:getSkillsets(lb, 1)).rows[2].value, "10.00")

	local skillsets = assert(page:getSkillsets(other_lb, 1))
	t:eq(skillsets.rows[1].value, "0.00%")
	t:eq(skillsets.rows[2].value, "0")
	t:eq(skillsets.rows[2].fraction, 0)
end

return test
