local Leaderboard = require("sea.leaderboards.Leaderboard")
local UserScores = require("sea.access.UserScores")
local json = require("web.json")

local test = {}

---@param id integer
---@return any
local function make_score_view(id)
	return {
		chartplay_id = id,
		user_id = 900 + id,
		replay_hash = "private-replay-hash",
		created_at = 1000 + id,
		accuracy = 0.02,
		rating = 4,
		rating_pp = 8.25,
		rating_rizu = 12.5,
		modifiers = {{id = 3, version = 2, value = "mirror"}},
		rate = 1.25,
		rate_type = "linear",
		mode = "mania",
		nearest = false,
		tap_only = true,
		const = true,
		custom = false,
		chartmeta = {
			hash = "public-chart-hash",
			index = 2,
			title = "Song",
			title_unicode = "曲",
			artist = "Artist",
			artist_unicode = "作者",
			name = "Insane",
			creator = "Mapper",
			level = 7,
			format = "osu",
			inputmode = "4key",
			audio_path = "private/audio.mp3",
		},
		chartdiff = {
			hash = "public-chart-hash",
			index = 2,
			mode = "mania",
			inputmode = "4key",
			rate = 1.25,
			duration = 120,
			start_time = 0,
			notes_count = 500,
			pattern_1 = "private-compute-data",
		},
		getNormAccuracy = function() return 0.98 end,
		getGrade = function() return "S" end,
	}
end

---@param t testing.T
function test.queries_all_categories_and_reuses_best_play(t)
	local view = make_score_view(1)
	local state = {best = 0, first = 0, recent = 0}
	local leaderboards = {
		getBestChartplaysFull = function()
			state.best = state.best + 1
			return {view}
		end,
		getFirstPlaceChartplaysFull = function()
			state.first = state.first + 1
			return {view}
		end,
		getRecentChartplaysFull = function()
			state.recent = state.recent + 1
			return {view}
		end,
	}
	local user_scores = UserScores(leaderboards --[[@as sea.Leaderboards]])
	local lb = Leaderboard()
	lb.id, lb.rating_calc = 1, "pp"

	local best = user_scores:getScores(lb, 1, "top")
	user_scores:getScores(lb, 1, "top")
	user_scores:getScores(lb, 1, "first")
	user_scores:getScores(lb, 1, "recent")

	t:eq(state.best, 1)
	t:eq(state.first, 1)
	t:eq(state.recent, 1)
	t:eq(best[1].rating, 8.25)
	t:eq(best[1].rating_calc, "pp")
end

---@param t testing.T
function test.projects_public_json_safe_score_fields(t)
	local view = make_score_view(2)
	local user_scores = UserScores({
		getBestChartplaysFull = function() return {view} end,
	} --[[@as sea.Leaderboards]])
	local lb = Leaderboard()
	lb.id, lb.rating_calc = 1, "rizu"
	local score = json.decode(json.encode(user_scores:getScores(lb, 1, "top")[1]))

	t:eq(score.id, 2)
	t:eq(score.rating, 12.5)
	t:eq(score.accuracy, 0.02)
	t:eq(score.norm_accuracy, 0.98)
	t:eq(score.created_at, 1002)
	t:eq(score.chartmeta.title, "Song")
	t:eq(score.chartdiff.rate, 1.25)
	t:eq(score.mods.modifiers[1].value, "mirror")
	t:eq(score.user_id, nil)
	t:eq(score.replay_hash, nil)
	t:eq(score.chartmeta.audio_path, nil)
	t:eq(score.chartdiff.pattern_1, nil)
end

return test
