local class = require("class")
local TotalRating = require("sea.leaderboards.TotalRating")

---@class sea.leaderboards.Rankings.Skill
---@field id string
---@field name string
---@field column sea.TotalRating.SkillColumn?

---@alias sea.leaderboards.Rankings.User {id: integer, name: string, country_code: string, avatar: string, online: boolean, enable_gradient: boolean, color_left: integer, color_right: integer}

---@class sea.leaderboards.Rankings.Entry
---@field rank integer
---@field user sea.leaderboards.Rankings.User
---@field rating number
---@field accuracy number
---@field ranked_plays integer
---@field total_plays integer
---@field rank_change integer?
---@field rating_change number?

---@class sea.leaderboards.Rankings.Pagination
---@field page integer
---@field per_page integer
---@field total_count integer
---@field pages_count integer

---@class sea.leaderboards.Rankings.Page: sea.leaderboards.Rankings.Pagination
---@field leaderboard_id integer
---@field skill string
---@field entries sea.leaderboards.Rankings.Entry[]

---@class sea.leaderboards.Rankings.AccountPage: sea.leaderboards.Rankings.Pagination
---@field type string
---@field entries {rank: integer, user: sea.leaderboards.Rankings.User, value: number}[]

---@class sea.leaderboards.Rankings
---@operator call: sea.leaderboards.Rankings
local Rankings = class()

Rankings.per_page = 50

---@type sea.leaderboards.Rankings.Skill[]
Rankings.skills = {{id = "overall", name = "Overall"}}
for _, skill in ipairs(TotalRating.skills) do
	table.insert(Rankings.skills, skill)
end

---@param leaderboards sea.Leaderboards
---@param user_connections sea.UserConnections
function Rankings:new(leaderboards, user_connections)
	self.leaderboards = leaderboards
	self.user_connections = user_connections
end

---@param lb sea.Leaderboard
---@param id string?
---@return sea.leaderboards.Rankings.Skill?
function Rankings:getSkill(lb, id)
	if not id or id == "overall" then
		return self.skills[1]
	end
	if lb.rating_calc == "rizu" then
		for _, skill in ipairs(self.skills) do
			if skill.id == id then
				return skill
			end
		end
	end
end

---@param user sea.User
---@return sea.leaderboards.Rankings.User
function Rankings:publicUser(user)
	return {
		id = user.id,
		name = user.name,
		country_code = user.country_code,
		avatar = user.avatar,
		online = self.user_connections:isUserOnline(user.id),
		enable_gradient = user.enable_gradient,
		color_left = user.color_left,
		color_right = user.color_right,
	}
end

---@type {[string]: sea.Users.Metric}
Rankings.metrics = {play_time = "play_time", play_count = "chartplays_count", charts = "chartmetas_count"}

---@param users sea.Users
---@param kind string
---@param page integer
---@return sea.leaderboards.Rankings.AccountPage?
function Rankings:getAccountPage(users, kind, page)
	local metric = self.metrics[kind]
	if not metric then return end
	local rows, total, pages, current = users:getPublicPage(page, self.per_page, nil, metric)
	local offset = (current - 1) * self.per_page
	---@type {rank: integer, user: sea.leaderboards.Rankings.User, value: number}[]
	local entries = {}
	for i, user in ipairs(rows) do
		entries[i] = {rank = offset + i, user = self:publicUser(user), value = user[metric]}
	end
	return {
		type = kind, page = current, per_page = self.per_page,
		total_count = total, pages_count = pages, entries = entries,
	}
end

---@param lb sea.Leaderboard
---@param skill sea.leaderboards.Rankings.Skill
---@param page integer
---@return sea.leaderboards.Rankings.Page
function Rankings:getPage(lb, skill, page)
	local column = skill.column
	local total = self.leaderboards:getLeaderboardUsersCount(lb.id, column)
	local pages = math.ceil(total / self.per_page)
	page = math.max(1, math.min(page, pages))
	local offset = (page - 1) * self.per_page
	local rows = self.leaderboards:getLeaderboardUsersFull(lb.id, self.per_page, offset, column)
	if not column and #rows > 0 then
		self.leaderboards:loadLeaderboardUsersHistory(lb.id, rows)
	end

	---@type sea.leaderboards.Rankings.Entry[]
	local entries = {}
	for i, row in ipairs(rows) do
		---@type sea.User
		local user = row.user
		entries[i] = {
			rank = column and offset + i or row.rank,
			user = self:publicUser(user),
			rating = row[column or "total_rating"],
			accuracy = row:getNormAccuracy(),
			ranked_plays = row.ranked_plays,
			total_plays = row.total_plays,
		}
		if not column then
			entries[i].rank_change = -row:getRankChange()
			entries[i].rating_change = row:getRatingChange()
		end
	end

	return {
		leaderboard_id = lb.id,
		skill = skill.id,
		page = page,
		per_page = self.per_page,
		total_count = total,
		pages_count = pages,
		entries = entries,
	}
end

return Rankings
