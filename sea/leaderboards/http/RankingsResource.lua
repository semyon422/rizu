local find_leaderboard = require("sea.leaderboards.http.find_leaderboard")
local positive_integer = require("sea.shared.http.positive_integer")
local Rankings = require("sea.leaderboards.Rankings")
local JsonResponse = require("sea.shared.http.JsonResponse")
local brand = require("brand")
local IResource = require("web.framework.IResource")

---@class sea.RankingsResource: web.IResource
---@operator call: sea.RankingsResource
local RankingsResource = IResource + {}

RankingsResource.routes = {
	{"/online", {GET = "getOnline"}},
	{"/api/v2/rankings", {GET = "getAccountRankingsJson"}},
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
	self.user_connections = user_connections
	self.rankings = Rankings(leaderboards, user_connections)
	self.users = users
	self.leaderboards = leaderboards
	self.views = views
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
function RankingsResource:getOnline(req, res, ctx)
	local users, anonymous_count = self.user_connections:getOnlineUsers()
	table.sort(users, function(a, b) return a.name:lower() < b.name:lower() end)
	ctx.users, ctx.anonymous_count = users, anonymous_count
	ctx.leaderboard = self.leaderboards:getLeaderboard(1)
	ctx.ranks = ctx.leaderboard and self.leaderboards:getRanksForUsers(ctx.leaderboard.id, users) or {}
	ctx.meta_tags.title = "Online Players - " .. brand.name
	self.views:render_send(res, "sea/leaderboards/http/online.etlua", ctx, true)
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
		local kind = Rankings.metrics[ranking_type] and ranking_type or "play_count"
		local result = self.rankings:getAccountPage(self.users, kind, page)
		---@cast result -?
		ctx.total_count = result.total_count
		ctx.pages_count = result.pages_count
		ctx.account_entries = result.entries
		page = result.page
		leaderboard_name = ({charts = "Charts", play_time = "Play Time", play_count = "Play Count"})[kind]
	end

	ctx.page_num = page
	ctx.ranking_type_tabs = self.ranking_type_tabs

	ctx.ranking_type = ranking_type
	ctx.leaderboard_name = leaderboard_name
	ctx.display_leaderboards = ranking_type == "rating"

	ctx.meta_tags["title"] = ("%s Leaderboard - %s"):format(leaderboard_name, brand.name)

	self.views:render_send(res, "sea/leaderboards/http/rankings.etlua", ctx, true)
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function RankingsResource:getRankingsJson(req, res, ctx)
	local page = positive_integer(ctx.query.page or "1")
	if not page then
		return JsonResponse.error(res, 400, "invalid_page", "Page must be a positive integer")
	end
	local lb = find_leaderboard(res, self.leaderboards, ctx.path_params.leaderboard_id)
	if not lb then return end
	local skill = self.rankings:getSkill(lb, ctx.query.skill)
	if not skill then
		return JsonResponse.error(res, 400, "invalid_skill", "Skill is unavailable for this leaderboard")
	end

	JsonResponse.send(res, self.rankings:getPage(lb, skill, page))
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function RankingsResource:getAccountRankingsJson(req, res, ctx)
	local page = positive_integer(ctx.query.page or "1")
	if not page then
		return JsonResponse.error(res, 400, "invalid_page", "Page must be a positive integer")
	end
	local result = self.rankings:getAccountPage(self.users, ctx.query.type or "play_count", page)
	if not result then
		return JsonResponse.error(res, 400, "invalid_type", "Type must be charts, play_count or play_time")
	end
	JsonResponse.send(res, result)
end

return RankingsResource
