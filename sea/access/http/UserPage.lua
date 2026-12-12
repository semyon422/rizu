local class = require("class")
local format = require("sea.shared.format")
local time_util = require("time_util")
local math_util = require("math_util")
local dan_list = require("sea.dan.dan_list")
local RatingCalc = require("sea.leaderboards.RatingCalc")
local TotalRating = require("sea.leaderboards.TotalRating")
local ModifierModel = require("sphere.models.ModifierModel")
local Format = require("sphere.views.Format")

---@class sea.UserPage
---@operator call: sea.UserPage
local UserPage = class()

UserPage.activityWeeks = 53

---@param users_access sea.UsersAccess
---@param session_user sea.User
---@param target_user sea.User
---@param leaderboards sea.Leaderboards
---@param dans sea.Dans
function UserPage:new(users_access, session_user, target_user, leaderboards, dans)
	self.usersAccess = users_access
	self.sessionUser = session_user
	self.targetUser = target_user
	self.leaderboards = leaderboards
	self.dans = dans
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
---@return sea.Chartplayview[]
function UserPage:getBestChartplays(lb, user_id)
	local cached = self.bestChartplays

	if cached and cached.lb_id == lb.id and cached.user_id == user_id then
		return cached.chartplayviews
	end

	local chartplayviews = self.leaderboards:getBestChartplaysFull(lb, user_id)
	self.bestChartplays = {lb_id = lb.id, user_id = user_id, chartplayviews = chartplayviews}
	return chartplayviews
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.Chartplayview[]
function UserPage:getSkillsetChartplays(lb, user_id)
	local cached = self.bestSkillsetChartplays

	if cached and cached.lb_id == lb.id and cached.user_id == user_id then
		return cached.chartplayviews
	end

	local chartplayviews = self.leaderboards:getBestSkillsetChartplays(lb, user_id, TotalRating.avg_count)
	self.bestSkillsetChartplays = {lb_id = lb.id, user_id = user_id, chartplayviews = chartplayviews}
	return chartplayviews
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.LeaderboardUser?
---@return sea.TotalRating?
function UserPage:getLeaderboardTotalRating(lb, user_id)
	local lb_user = self.leaderboards:getLeaderboardUser(lb.id, user_id)

	if not lb_user then
		return nil
	end

	-- Skillsets are not stored on the leaderboard user: total them from the best plays in the DB.
	-- Each skillset takes its own best plays, which may fall outside the overall top plays.
	local total_rating = TotalRating()
	total_rating:calc(self:getBestChartplays(lb, user_id))
	total_rating:calcSkillsets(self:getSkillsetChartplays(lb, user_id))

	return lb_user, total_rating
end

---@alias sea.UserPage.SkillsetRow { label: string, value: string, fraction: number, color: string, x: number, y: number, vertex_x: number, vertex_y: number, label_x: number, label_y: number }
---@alias sea.UserPage.Skillsets { rows: sea.UserPage.SkillsetRow[], points: string, outer_points: string, mid_points: string }

-- Radar/bar data for accuracy + the 4 skillsets of the given leaderboard,
-- so switching leaderboards on the profile also switches the radar values.
-- Always returned (zero-filled without an entry on that leaderboard) so the chart is shown on every profile.
---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.UserPage.Skillsets
function UserPage:getSkillsets(lb, user_id)
	local lb_user, total_rating = self:getLeaderboardTotalRating(lb, user_id)

	local accuracy = lb_user and lb_user:getNormAccuracy() or 0
	local speed = total_rating and total_rating.rating_speed or 0
	local stamina = total_rating and total_rating.rating_stamina or 0
	local jacks = total_rating and total_rating.rating_jacks or 0
	local technical = total_rating and total_rating.rating_technical or 0

	-- Accuracy is 0-100 (already 0-1 normalized); skillsets are capped at 45.
	---@type sea.UserPage.SkillsetRow[]
	local rows = {
		{label = "Accuracy", value = ("%0.2f%%"):format(accuracy * 100), fraction = accuracy, color = "#38bdf8", x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
		{label = "Speed", value = format.float4(speed), fraction = speed / 45, color = "#96d323", x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
		{label = "Stamina", value = format.float4(stamina), fraction = stamina / 45, color = "#f5b82e", x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
		{label = "Jacks", value = format.float4(jacks), fraction = jacks / 45, color = "#d97724", x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
		{label = "Technical", value = format.float4(technical), fraction = technical / 45, color = "#a78bfa", x = 0, y = 0, vertex_x = 0, vertex_y = 0, label_x = 0, label_y = 0},
	}

	local cx, cy, radius = 120, 100, 62
	local points = {}
	local outer_points = {}
	local mid_points = {}

	local function round(n)
		return math.floor(n * 10 + 0.5) / 10
	end

	for i, row in ipairs(rows) do
		row.fraction = math.max(0, math.min(1, row.fraction))

		local angle = math.rad(-90 + (i - 1) * 72)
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
			round(cx + cos * radius * 0.5),
			round(cy + sin * radius * 0.5)
		))
	end

	return {
		rows = rows,
		points = table.concat(points, " "),
		outer_points = table.concat(outer_points, " "),
		mid_points = table.concat(mid_points, " "),
	}
end

---@param lb sea.Leaderboard
---@param user_id integer
---@param _type "top"|"first"|"recent"
---@return table
---@return sea.TotalRating
function UserPage:getScores(lb, user_id, _type)
	---@type sea.Chartplayview[]
	local chartplayviews = {}

	if _type == "top" then
		chartplayviews = self:getBestChartplays(lb, user_id)
	elseif _type == "first" then
		chartplayviews = self.leaderboards:getFirstPlaceChartplaysFull(lb, user_id)
	elseif _type == "recent" then
		chartplayviews = self.leaderboards:getRecentChartplaysFull(lb, user_id)
	end

	local total_rating = TotalRating()
	total_rating:calc(chartplayviews)

	local scores = {}

	for i, cpv in ipairs(chartplayviews) do
		local chartmeta = cpv.chartmeta
		local chartdiff = cpv.chartdiff

		---@type number
		local rating = cpv[RatingCalc:column(lb.rating_calc)]
		local artist = chartmeta and chartmeta.artist or "?"
		local title = chartmeta and chartmeta.title or "?"
		local name = chartmeta and chartmeta.name or "?"
		local creator = chartmeta and chartmeta.creator
		local rate = chartdiff and chartdiff.rate or "?"
		local inputmode = chartdiff and Format.inputMode(chartdiff.inputmode) or "?"
		local modifiers = ModifierModel:getString(cpv.modifiers)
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
		if cpv.const then
			table.insert(mods, "CONST")
		end
		if cpv.tap_only then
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
			norm_accuracy = cpv:getNormAccuracy(),
			time_since = time_util.time_ago_in_words(cpv.created_at),
			grade = cpv:getGrade(),
			rating = lb.rating_calc == "pp" and math_util.round(rating, 1) or ("%0.2f"):format(rating),
			rating_postfix = rating_postfix,
		}
	end

	return scores, total_rating
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.TotalRating
function UserPage:getTotalRating(lb, user_id)
	local total_rating = TotalRating()
	total_rating:calc(self:getBestChartplays(lb, user_id))
	if lb.rating_calc == "rizu" then
		-- Same per-skillset pool as the stored total, see Leaderboards:updateLeaderboardUser.
		total_rating:calcSkillsets(self:getSkillsetChartplays(lb, user_id))
	end
	return total_rating
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return string?
function UserPage:getTopPlayRating(lb, user_id)
	local best = self:getBestChartplays(lb, user_id)[1]

	if not best then
		return nil
	end

	---@type number
	local rating = best[RatingCalc:column(lb.rating_calc)]

	if lb.rating_calc == "pp" then
		return tostring(math_util.round(rating, 1))
	end

	return ("%0.2f"):format(rating)
end

---@alias sea.UserPage.DanRow { category: string, name: string, rate: number, level: number, time: number }}

function UserPage:getDanClears()
	local clears = self.dans:getUserDanClears(self.targetUser)

	---@type {[string]: sea.UserPage.DanRow }
	local peaks = {}

	for _, clear in ipairs(clears) do
		local dan = dan_list[clear.dan_id]
		local peak = peaks[dan.category]

		if (peak and dan.level > peak.level) or not peak then
			peak = {
				category = dan.category,
				name = dan.name,
				rate = clear.rate,
				time = clear.time,
				level = dan.level
			}
		end

		peaks[dan.category] = peak
	end

	---@type sea.UserPage.DanRow[]
	local t = {}

	for _, v in pairs(peaks) do
		table.insert(t, v)
	end

	table.sort(t, function (a, b)
		return a.level > b.level
	end)

	return t
end

return UserPage
