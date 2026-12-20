local class = require("class")
local TotalRating = require("sea.leaderboards.TotalRating")
local UserScores = require("sea.access.UserScores")

---@class sea.access.UserProfile.Data
---@field id integer
---@field name string
---@field avatar string
---@field country_code string
---@field online boolean?
---@field created_at integer
---@field play_time integer
---@field leaderboard_id integer
---@field rating number
---@field rank integer?
---@field accuracy number? Normalized accuracy from 0 to 1
---@field skills sea.access.UserProfile.Skills?

---@class sea.access.UserProfile.Skills
---@field speed number
---@field stamina number
---@field jacks number
---@field technical number

---@class sea.access.UserProfile
---@operator call: sea.access.UserProfile
---@field leaderboards sea.Leaderboards
---@field userScores sea.access.UserScores
local UserProfile = class()

---@param leaderboards sea.Leaderboards
---@param user_scores sea.access.UserScores?
function UserProfile:new(leaderboards, user_scores)
	self.leaderboards = leaderboards
	self.userScores = user_scores or UserScores(leaderboards)
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.LeaderboardUser?
---@return sea.TotalRating
function UserProfile:getLeaderboardTotalRating(lb, user_id)
	local cached = self.leaderboardRating
	if cached and cached.lb_id == lb.id and cached.user_id == user_id then
		return cached.entry, cached.rating
	end

	local entry = self.leaderboards:getLeaderboardUser(lb.id, user_id)
	local rating = TotalRating()
	if not (lb.rating_calc == "rizu" and entry and rating:loadRizu(entry)) then
		---@type sea.TotalRating.SkillValues[]?
		local skills
		if entry or lb.rating_calc == "rizu" then
			skills = self.leaderboards:getBestSkillsetRatings(lb, user_id, rating.avg_count)
		end
		rating:calc(self.userScores:getBestChartplays(lb, user_id), skills)
	end

	self.leaderboardRating = {lb_id = lb.id, user_id = user_id, entry = entry, rating = rating}
	return entry, rating
end

---@param user sea.User
---@param lb sea.Leaderboard
---@return sea.access.UserProfile.Data
function UserProfile:getProfile(user, lb)
	local entry, total_rating = self:getLeaderboardTotalRating(lb, user.id)
	---@type sea.access.UserProfile.Skills?
	local skills
	if entry then
		skills = {
			speed = total_rating.rating_speed,
			stamina = total_rating.rating_stamina,
			jacks = total_rating.rating_jacks,
			technical = total_rating.rating_technical,
		}
	end

	return {
		id = user.id,
		name = user.name,
		avatar = user.avatar,
		country_code = user.country_code,
		online = user.online,
		created_at = user.created_at,
		play_time = user.play_time,
		leaderboard_id = lb.id,
		rating = total_rating:get(lb.rating_calc),
		rank = entry and entry.rank,
		accuracy = entry and entry:getNormAccuracy(),
		skills = skills,
	}
end

return UserProfile
