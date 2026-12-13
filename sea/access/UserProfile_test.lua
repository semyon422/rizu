local UserProfile = require("sea.access.UserProfile")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local User = require("sea.access.User")

local test = {}

---@param t testing.T
function test.profile_contains_only_public_fields(t)
	local lb = Leaderboard()
	lb.id = 3
	lb.rating_calc = "rizu"

	local entry = LeaderboardUser()
	entry.rank = 7
	entry.total_rating = 41.5
	entry.total_accuracy = 0.01
	entry.rating_speed = 22
	entry.rating_stamina = 18
	entry.rating_jacks = 12
	entry.rating_technical = 9

	local leaderboards = {
		getLeaderboardUser = function(_, leaderboard_id, user_id)
			t:eq(leaderboard_id, lb.id)
			t:eq(user_id, 5)
			return entry
		end,
	}
	local user_scores = {
		getBestChartplays = function()
			error("cached Rizu rating should not fetch chartplays")
		end,
	}
	local profile = UserProfile(leaderboards --[[@as any]], user_scores --[[@as any]])

	local user = User()
	user.id = 5
	user.name = "Player"
	user.avatar = "avatar.png"
	user.country_code = "us"
	user.online = true
	user.created_at = 100
	user.play_time = 3600
	user.description = "private-ish profile text"
	user.discord = "secret handle"
	user.banner = "banner.png"
	user.custom_link = "https://example.com"
	user.is_banned = true

	local data = profile:getProfile(user, lb)
	t:tdeq(data, {
		id = 5,
		name = "Player",
		avatar = "avatar.png",
		country_code = "us",
		online = true,
		created_at = 100,
		play_time = 3600,
		leaderboard_id = 3,
		rating = 41.5,
		rank = 7,
		accuracy = entry:getNormAccuracy(),
		skills = {speed = 22, stamina = 18, jacks = 12, technical = 9},
	})
end

---@param t testing.T
function test.rating_and_profile_data_are_cached(t)
	local lb = Leaderboard()
	lb.id = 4
	lb.rating_calc = "rizu"

	local state = {leaderboard_calls = 0, skillset_calls = 0, chartplay_calls = 0}
	local leaderboards = {
		getLeaderboardUser = function()
			state.leaderboard_calls = state.leaderboard_calls + 1
		end,
		getBestSkillsetRatings = function()
			state.skillset_calls = state.skillset_calls + 1
			return {}
		end,
	}
	local user_scores = {
		getBestChartplays = function()
			state.chartplay_calls = state.chartplay_calls + 1
			return {}
		end,
	}
	local profile = UserProfile(leaderboards --[[@as any]], user_scores --[[@as any]])
	local user = User()
	user.id = 9

	local data = profile:getProfile(user, lb)
	t:eq(data.rating, 0)
	t:eq(data.rank, nil)
	t:eq(data.accuracy, nil)
	t:eq(data.skills, nil)

	profile:getProfile(user, lb)
	t:eq(state.leaderboard_calls, 1)
	t:eq(state.skillset_calls, 1)
	t:eq(state.chartplay_calls, 1)
end

return test
