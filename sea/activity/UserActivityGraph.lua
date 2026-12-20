local class = require("class")
local ActivityDate = require("sea.activity.ActivityDate")

---@class sea.UserActivityGraph
---@operator call: sea.UserActivityGraph
local UserActivityGraph = class()

---@param activity_repo sea.ActivityRepo
function UserActivityGraph:new(activity_repo)
	self.activity_repo = activity_repo
end

---@param user_id integer
---@param timezone sea.Timezone
---@param start_date sea.ActivityDate
---@param end_date sea.ActivityDate
---@return sea.UserActivityDay[]
function UserActivityGraph:getUserActivityDays(user_id, timezone, start_date, end_date)
	return self.activity_repo:getUserActivityDays(user_id, timezone, start_date, end_date)
end

---@param user_id integer
---@param timezone sea.Timezone
---@return sea.UserActivityDay[]
function UserActivityGraph:getYearActivity(user_id, timezone)
	local date_t = os.date("*t", os.time() + 3600 * 24)
	---@cast date_t -string

	return self:getUserActivityDays(
		user_id,
		timezone,
		ActivityDate(date_t.year - 1, date_t.month, date_t.day),
		ActivityDate(date_t.year, date_t.month, date_t.day)
	)
end

---@param user_id integer
---@param timezone sea.Timezone
---@return {date: string, count: integer}[]
function UserActivityGraph:getPublicActivity(user_id, timezone)
	local days = self:getYearActivity(user_id, timezone)
	---@type {date: string, count: integer}[]
	local public_days = {}

	for _, day in ipairs(days) do
		table.insert(public_days, {
			date = ("%04d-%02d-%02d"):format(day.year, day.month, day.day),
			count = day.count,
		})
	end

	return public_days
end

---@param user_id integer
function UserActivityGraph:recomputeUserActivity(user_id)
	self.activity_repo:recomputeUserActivity(user_id)
end

---@param user_id integer
---@param time integer
function UserActivityGraph:increaseUserActivity(user_id, time)
	self.activity_repo:increaseUserActivity(user_id, time)
end

return UserActivityGraph
