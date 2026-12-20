local class = require("class")
local erfunc = require("chart.scoring.erfunc")

---@class sea.LeaderboardUser
---@operator call: sea.LeaderboardUser
---@field id integer
---@field leaderboard_id integer
---@field user_id integer
---@field user sea.User? Preloaded by getLeaderboardUsersFull
---@field total_rating number
---@field total_accuracy number
---@field rating_speed number?
---@field rating_stamina number?
---@field rating_jacks number?
---@field rating_technical number?
---@field total_plays integer
---@field play_time number?
---@field ranked_plays integer
---@field rank integer
---@field updated_at integer
---@field history sea.LeaderboardUserHistory?
local LeaderboardUser = class()

LeaderboardUser.change_days = 31

---@param accuracy number
---@return number
function LeaderboardUser.normalizeAccuracy(accuracy)
	return erfunc.erf(0.032 / (accuracy * math.sqrt(2)))
end

---@return number
function LeaderboardUser:getNormAccuracy()
	return LeaderboardUser.normalizeAccuracy(self.total_accuracy)
end

---@param days integer?
---@return integer
function LeaderboardUser:getRankChange(days)
	local history = self.history
	if not history then return 0 end
	return self.rank - history:getRank(days or self.change_days)
end

---@param days integer?
---@return integer
function LeaderboardUser:getRatingChange(days)
	local history = self.history
	if not history then return 0 end
	return self.total_rating - history:getRating(days or self.change_days)
end

---@param days integer?
---@return integer
function LeaderboardUser:getAccuracyChange(days)
	local history = self.history
	if not history then return 0 end
	return self.total_accuracy - history:getAccuracy(days or self.change_days)
end

return LeaderboardUser
