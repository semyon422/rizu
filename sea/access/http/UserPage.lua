local class = require("class")
local format = require("sea.shared.format")
local time_util = require("time_util")
local math_util = require("math_util")
local RatingCalc = require("sea.leaderboards.RatingCalc")
local TotalRating = require("sea.leaderboards.TotalRating")
local ModifierModel = require("sphere.models.ModifierModel")
local Format = require("sphere.views.Format")
local UserScores = require("sea.access.UserScores")
local UserProfile = require("sea.access.UserProfile")

---@class sea.UserPage
---@operator call: sea.UserPage
---@field userProfile sea.access.UserProfile
local UserPage = class()

UserPage.activityWeeks = 53

---@param users_access sea.UsersAccess
---@param session_user sea.User
---@param target_user sea.User
---@param leaderboards sea.Leaderboards
function UserPage:new(users_access, session_user, target_user, leaderboards)
	self.usersAccess = users_access
	self.sessionUser = session_user
	self.targetUser = target_user
	self.leaderboards = leaderboards
	self.userScores = UserScores(leaderboards)
	self.userProfile = UserProfile(leaderboards, self.userScores)
end

---@return boolean
function UserPage:canUpdate()
	return self.usersAccess:canUpdateSelf(self.sessionUser, self.targetUser, os.time())
end

---@param user_activity_days sea.UserActivityDay[]
---@param timezone sea.Timezone
function UserPage:setActivity(user_activity_days, timezone)
	---@type {[string]: number} activity key should have %d-%m-%Y format
	local activity = {}

	for _, uad in ipairs(user_activity_days) do
		activity[("%02d-%02d-%04d"):format(uad.day, uad.month, uad.year)] = uad.count
	end

	self.activity = activity

	self.currentDate = os.date("!*t", os.time() + timezone:seconds())
	self.currentDateStartTime = os.time({
		year = self.currentDate.year,
		month = self.currentDate.month,
		day = self.currentDate.day,
	})
	self.currentWeekDay = self.currentDate.wday -- Sunday is 1 | Saturday is 7
	self.maxDays = self.activityWeeks * 7 - (7 - self.currentWeekDay)
end

---@return { name: string, span: number }[]
function UserPage:getActivityWeekLabels()
	local t = {}
	---@type string
	local current_month_name
	local span = 0

	for week = 1, self.activityWeeks do
		local delta = (((week - 1) * 7) + 1) - self.maxDays
		local month = os.date("%b", self.currentDateStartTime + (delta * 60 * 60 * 24))
		---@cast month string

		if not current_month_name then
			current_month_name = month
			span = span + 1
		elseif month ~= current_month_name then
			table.insert(t, {name = current_month_name, span = span})
			current_month_name = month
			span = 1
		else
			span = span + 1
		end
	end

	table.insert(t, {name = current_month_name, span = span})
	return t
end

---@param week_num number
---@return string?
function UserPage:getActivityWeekDayLabel(week_num)
	if week_num == 2 then
		return "Mon"
	elseif week_num == 4 then
		return "Wed"
	elseif week_num == 6 then
		return "Fri"
	end
end

---@return {date: string, activity: integer}[]
--- Returns a table of rows. Row is a day of the week.
--- Activity is a number from 0 to 4.
function UserPage:getActivityRectangles()
	local rows = {}

	for week_day = 1, 7 do
		local rectangles = self.currentWeekDay >= week_day and self.activityWeeks or (self.activityWeeks - 1)
		local row = {}

		for week = 1, rectangles do
			local delta = (((week - 1) * 7) + week_day) - self.maxDays
			local date = os.date("%d-%m-%Y", self.currentDateStartTime + (delta * 60 * 60 * 24))
			local count = self.activity[date] or 0
			local activity = math.min(4, math.ceil(count / 10))
			table.insert(row, {date = date, activity = activity, count = count})
		end

		table.insert(rows, row)
	end

	return rows
end

---@return string
function UserPage:formatLastSeen()
	return time_util.time_ago_in_words(self.targetUser.latest_activity)
end

---@return string
function UserPage:formatPlayTime()
	local play_time = self.targetUser.play_time
	local hours = math.floor(play_time / 3600)
	local minutes = math.floor(play_time % 3600 / 60)

	if minutes < 1 then
		return ("No play time")
	elseif hours < 1 then
		return ("%i minutes"):format(minutes)
	end

	return ("%i hours"):format(hours)
end

---@param play_time number
---@return string
function UserPage:formatPlayTimeHours(play_time)
	return ("%dh"):format(math.floor(play_time / 3600))
end

---@param rank integer?
---@param player_count integer?
---@return number?
function UserPage:getTopPercent(rank, player_count)
	if not rank or rank <= 0 or not player_count or player_count <= 0 then
		return nil
	end

	return math.min(100, rank / player_count * 100)
end

---@param rank integer?
---@param player_count integer?
---@return string
function UserPage:formatTopPercent(rank, player_count)
	local percent = self:getTopPercent(rank, player_count)

	if not percent then
		return "?"
	end

	if percent < 0.01 then
		return "<0.01%"
	end

	return ("%.2f%%"):format(percent)
end

---@return string
function UserPage:formatRole()
	local time = os.time()

	if self.targetUser:hasRole("owner", time, true) then
		return "Project leader"
	elseif self.targetUser:hasRole("admin", time, true) then
		return "Admin"
	elseif self.targetUser:hasRole("moderator", time, true) then
		return "Moderator"
	elseif self.targetUser:hasRole("donator", time, true) then
		return "Donator"
	end

	return ""
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.LeaderboardUser?
---@return sea.TotalRating
function UserPage:getLeaderboardTotalRating(lb, user_id)
	return self.userProfile:getLeaderboardTotalRating(lb, user_id)
end

---@alias sea.UserPage.SkillsetRow { label: string, value: string, fraction: number, bar_fraction: number, x: number, y: number, vertex_x: number, vertex_y: number, label_x: number, label_y: number }
---@alias sea.UserPage.Skillsets { rows: sea.UserPage.SkillsetRow[], points: string, outer_points: string, mid_points: string, inner_points: string }

-- Radar/bar data for accuracy + the 4 skillsets of the given leaderboard,
-- so switching leaderboards on the profile also switches the radar values.
-- Always returned (zero-filled without an entry on that leaderboard) so the chart is shown on every profile.
---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.UserPage.Skillsets
function UserPage:getSkillsets(lb, user_id)
	local lb_user, total_rating = self:getLeaderboardTotalRating(lb, user_id)

	local accuracy = lb_user and lb_user:getNormAccuracy() or 0
	---@type sea.UserPage.SkillsetRow[]
	local rows = {
		{label = "Accuracy", value = ("%0.2f%%"):format(accuracy * 100), fraction = accuracy, bar_fraction = accuracy, x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
	}
	for _, skill in ipairs(TotalRating.skills) do
		local value = lb_user and total_rating[skill.column] or 0
		table.insert(rows, {
			label = skill.name, value = format.float4(value), fraction = value / 45, bar_fraction = 0,
			x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0,
		})
	end

	-- Bars read as a balance against the strongest skillset (website_design),
	-- unlike the radar which keeps the absolute 0-45 scale. Accuracy keeps
	-- its own 0-1 fraction as its bar width.
	local max_skill_fraction = 0

	for i = 2, #rows do
		max_skill_fraction = math.max(max_skill_fraction, rows[i].fraction)
	end

	for i = 2, #rows do
		rows[i].bar_fraction = max_skill_fraction > 0 and rows[i].fraction / max_skill_fraction or 0
	end

	local cx, cy, radius = 120, 100, 62
	local points = {}
	local outer_points = {}
	local mid_points = {}
	local inner_points = {}

	local function round(n)
		return math.floor(n * 10 + 0.5) / 10
	end

	for i, row in ipairs(rows) do
		row.fraction = math.max(0, math.min(1, row.fraction))

		local angle = math.rad(-90 + (i - 1) * 360 / #rows)
		local cos = math.cos(angle)
		local sin = math.sin(angle)

		row.x = round(cx + cos * radius * row.fraction)
		row.y = round(cy + sin * radius * row.fraction)
		row.vertex_x = round(cx + cos * radius)
		row.vertex_y = round(cy + sin * radius)
		row.label_x = round(cx + cos * radius * 1.29)
		row.label_y = round(cy + sin * radius * 1.29)

		table.insert(points, ("%s,%s"):format(row.x, row.y))
		table.insert(outer_points, ("%s,%s"):format(row.vertex_x, row.vertex_y))
		table.insert(mid_points, ("%s,%s"):format(
			round(cx + cos * radius * 0.66),
			round(cy + sin * radius * 0.66)
		))
		table.insert(inner_points, ("%s,%s"):format(
			round(cx + cos * radius * 0.33),
			round(cy + sin * radius * 0.33)
		))
	end

	return {
		rows = rows,
		points = table.concat(points, " "),
		outer_points = table.concat(outer_points, " "),
		mid_points = table.concat(mid_points, " "),
		inner_points = table.concat(inner_points, " "),
	}
end

---@param lb sea.Leaderboard
---@param user_id integer
---@param _type "top"|"first"|"recent"
---@return table[]
function UserPage:getScores(lb, user_id, _type)
	local user_scores = self.userScores:getScores(lb, user_id, _type)
	---@type table[]
	local scores = {}

	for i, score in ipairs(user_scores) do
		local chartmeta = score.chartmeta
		local chartdiff = score.chartdiff
		local artist = chartmeta and chartmeta.artist or "?"
		local title = chartmeta and chartmeta.title or "?"
		local name = chartmeta and chartmeta.name or "?"
		local creator = chartmeta and chartmeta.creator
		local rate = chartdiff and chartdiff.rate or "?"
		local inputmode = chartdiff and Format.inputMode(chartdiff.inputmode) or "?"
		local modifiers = ModifierModel:getString(score.mods.modifiers)
		local rating_postfix = RatingCalc:postfix(lb.rating_calc):upper()

		local chart_name = ""

		if creator and creator ~= "" then
			chart_name = ("[%s] %s by %s"):format(inputmode, name, creator)
		else
			chart_name = ("[%s] %s"):format(inputmode, name)
		end

		local mods = {}

		if rate ~= 1 then
			table.insert(mods, ("%sX"):format(rate))
		end
		if score.mods.const then
			table.insert(mods, "CONST")
		end
		if score.mods.tap_only then
			table.insert(mods, "TAP")
		end
		table.insert(mods, modifiers)

		scores[i] = {
			song_name = ("%s - %s"):format(artist, title),
			chart_name = chart_name,
			artist = artist,
			title = title,
			inputmode = inputmode,
			difficulty = name,
			creator = creator or "",
			mods_line = table.concat(mods, " "),
			norm_accuracy = score.norm_accuracy,
			time_since = time_util.time_ago_in_words(score.created_at),
			grade = score.grade,
			rating = lb.rating_calc == "pp" and math_util.round(score.rating, 1) or ("%0.2f"):format(score.rating),
			rating_postfix = rating_postfix,
		}
	end

	return scores
end

return UserPage
