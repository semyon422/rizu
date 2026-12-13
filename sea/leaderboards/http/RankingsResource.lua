local Rankings = require("sea.leaderboards.Rankings")
local JsonResponse = require("sea.shared.http.JsonResponse")
local brand = require("brand")
local IResource = require("web.framework.IResource")

---@class sea.RankingsResource: web.IResource
---@operator call: sea.RankingsResource
local RankingsResource = IResource + {}

RankingsResource.routes = {
	{"/rankings", {
		GET = "getRankings",
	}},
	{"/api/v2/leaderboards/:leaderboard_id/rankings", {
		GET = "getRankingsJson",
	}},
}

RankingsResource.ranking_type_tabs = {
	{name = "Rating", id = "rating"},
	{name = "Charts", id = "charts"},
	{name = "Play count", id = "play_count"},
	{name = "Play time", id = "play_time"},
	-- {name = "Social rating", id = "social_rating"},
}

---@param users sea.Users
---@param leaderboards sea.Leaderboards
---@param views web.Views
---@param user_connections sea.UserConnections
function RankingsResource:new(users, leaderboards, views, user_connections)
	self.rankings = Rankings(leaderboards, user_connections)
	self.users = users
	self.leaderboards = leaderboards
	self.views = views
	self.user_connections = user_connections
end

---@param leaderboard sea.Leaderboard
---@return string[] rules_allowed
---@return string[] rules_disallowed
function RankingsResource:getRules(leaderboard)
	local rules_allowed = {}
	local rules_disallowed = {}

	local function addRule(condition, text)
		if condition then
			table.insert(rules_allowed, text)
		else
			table.insert(rules_disallowed, text)
		end
	end

	addRule(leaderboard.allow_const, "Constant scroll speed")
	addRule(leaderboard.allow_pause, "Pauses")
	addRule(leaderboard.allow_modifiers, "Modifiers")
	addRule(leaderboard.allow_reorder, "Column reorder (Mirror, Random, etc...)")
	addRule(leaderboard.allow_free_timings, "Score system customization")
	addRule(not leaderboard.pass, "HP fails")

	if leaderboard.judges == "fc" then
		table.insert(rules_disallowed, "Misses")
	elseif leaderboard.judges == "pfc" then
		table.insert(rules_disallowed, "Not perfect hits")
	end

	if leaderboard.nearest == "disabled" then
		table.insert(rules_disallowed, "Nearest input")
	elseif leaderboard.nearest == "enabled" then
		table.insert(rules_disallowed, "Enabled nearest input")
	end

	return rules_allowed, rules_disallowed
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function RankingsResource:getRankings(req, res, ctx)
	local query = ctx.query

	local page = math.floor(tonumber(query.page) or 1)
	local leaderboard_id = math.max(tonumber(query.leaderboard_id) or 1)

	ctx.leaderboard_id = leaderboard_id
	ctx.main_container_type = "none"

	---@type sea.RankingType
	local ranking_type = query.ranking_type or "rating"
	local leaderboard_name = ""

	local per_page = Rankings.per_page
	ctx.users_per_page = per_page
	if ranking_type == "rating" then
		local lbs = self.leaderboards
		local lb = lbs:getLeaderboard(leaderboard_id)
		if not lb then
			res.status = 404
			self.views:render_send(res, "sea/shared/http/not_found.etlua", ctx, true)
			return
		end

		local selected = self.rankings:getSkill(lb, query.skill) or Rankings.skills[1]
		local result = self.rankings:getPage(lb, selected, page)
		ctx.skill_tabs = lb.rating_calc == "rizu" and Rankings.skills or nil
		ctx.skill = selected
		ctx.leaderboards = lbs:getLeaderboards()
		ctx.leaderboard = lb
		ctx.total_count = result.total_count
		ctx.pages_count = result.pages_count
		page = result.page
		ctx.leaderboard_users = result.entries
		leaderboard_name = selected.column and (lb.name .. " " .. selected.name) or lb.name
		ctx.rules_allowed, ctx.rules_disallowed = self:getRules(lb)
	else
		local order = "chartplays_count"
		leaderboard_name = "Play Count"
		if ranking_type == "charts" then
			order = "chartmetas_count"
			leaderboard_name = "Charts"
		elseif ranking_type == "play_time" then
			order = "play_time"
			leaderboard_name = "Play Time"
		end
		ctx.total_count = self.users:getUsersCount()
		ctx.pages_count = math.ceil(ctx.total_count / per_page)
		page = math.max(1, math.min(page, ctx.pages_count))
		local users = self.users:getUsers(order, per_page, (page - 1) * per_page)
		ctx.users = users

		for _, user in ipairs(users) do
			user.online = self.user_connections:isUserOnline(user.id)
		end
	end

	ctx.page_num = page
	ctx.ranking_type_tabs = self.ranking_type_tabs

	ctx.ranking_type = ranking_type
	ctx.leaderboard_name = leaderboard_name
	ctx.display_leaderboards = ranking_type == "rating"

	ctx.meta_tags["title"] = ("%s Leaderboard - %s"):format(leaderboard_name, brand.name)

	self.views:render_send(res, "sea/leaderboards/http/rankings.etlua", ctx, true)
end

---@param value string
---@return integer?
local function positive_integer(value)
	local n = value:match("^%d+$") and tonumber(value)
	if n and n > 0 and n <= 9007199254740991 then
		return n
	end
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function RankingsResource:getRankingsJson(req, res, ctx)
	local id = positive_integer(ctx.path_params.leaderboard_id)
	if not id then
		return JsonResponse.error(res, 400, "invalid_leaderboard_id", "Leaderboard ID must be a positive integer")
	end
	local page = positive_integer(ctx.query.page or "1")
	if not page then
		return JsonResponse.error(res, 400, "invalid_page", "Page must be a positive integer")
	end
	local lb = self.leaderboards:getLeaderboard(id)
	if not lb then
		return JsonResponse.error(res, 404, "leaderboard_not_found", "Leaderboard does not exist")
	end
	local skill = self.rankings:getSkill(lb, ctx.query.skill)
	if not skill then
		return JsonResponse.error(res, 400, "invalid_skill", "Skill is unavailable for this leaderboard")
	end

	JsonResponse.send(res, self.rankings:getPage(lb, skill, page))
end

return RankingsResource
