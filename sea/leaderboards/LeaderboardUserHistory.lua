local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local class = require("class")
local time_util = require("time_util")

---@class sea.LeaderboardUserHistory
---@operator call: sea.LeaderboardUserHistory
---@field id integer
---@field leaderboard_id integer
---@field user_id integer
---@field total_rating number[]
---@field total_accuracy number[]
---@field rank integer[]
---@field updated_at integer
local LeaderboardUserHistory = class()

LeaderboardUserHistory.size = 90

---@param index integer
---@param time integer?
function LeaderboardUserHistory:getIndex(index, time)
	local day = time_util.unix_day(time or self.updated_at)
	return (day - index) % self.size + 1
end

---@param index integer
---@return integer
function LeaderboardUserHistory:getRank(index)
	return self.rank[self:getIndex(index)]
end

---@param index integer
---@return number
function LeaderboardUserHistory:getRating(index)
	return self.total_rating[self:getIndex(index)]
end

---@param index integer
---@return number
function LeaderboardUserHistory:getAccuracy(index)
	return self.total_accuracy[self:getIndex(index)]
end

---@return integer[]
function LeaderboardUserHistory:getRanks()
	---@type integer[]
	local ranks = {}
	for i = 1, self.size do
		ranks[i] = self:getRank(i)
	end
	return ranks
end

---@return number[]
function LeaderboardUserHistory:getRatings()
	---@type integer[]
	local ratings = {}
	for i = 1, self.size do
		ratings[i] = self:getRating(i)
	end
	return ratings
end

---@alias sea.leaderboards.LeaderboardUserHistory.Day {date: string, rank: integer, rating: number, accuracy: number}

---@return sea.leaderboards.LeaderboardUserHistory.Day[]
function LeaderboardUserHistory:getDays()
	---@type sea.leaderboards.LeaderboardUserHistory.Day[]
	local days = {}
	for i = self.size, 1, -1 do
		local accuracy = self:getAccuracy(i)
		table.insert(days, {
			date = os.date("!%Y-%m-%d", self.updated_at - (i - 1) * 86400),
			rank = self:getRank(i),
			rating = self:getRating(i),
			accuracy = accuracy > 0 and LeaderboardUser.normalizeAccuracy(accuracy) or 0,
		})
	end
	return days
end

return LeaderboardUserHistory
