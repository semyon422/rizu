local find_leaderboard = require("sea.leaderboards.http.find_leaderboard")
local types = require("sea.shared.types")
local IResource = require("web.framework.IResource")
local UserProfile = require("sea.access.UserProfile")
local UserScores = require("sea.access.UserScores")
local JsonResponse = require("sea.shared.http.JsonResponse")
local positive_integer = require("sea.shared.http.positive_integer")

---@class sea.access.http.UserApiResource: web.IResource
---@operator call: sea.access.http.UserApiResource
local UserApiResource = IResource + {}

UserApiResource.routes = {
	{"/api/v2/users", {GET = "getUsers"}},
	{"/api/v2/users/:user_id/history", {GET = "getHistory"}},
	{"/api/v2/users/:user_id/stats", {GET = "getStats"}},
	{"/api/v2/users/:user_id/badges", {GET = "getBadges"}},
	{"/api/v2/users/:user_id/dans", {GET = "getDans"}},
	{"/api/v2/users/:user_id", {GET = "getProfile"}},
	{"/api/v2/users/:user_id/scores", {GET = "getScores"}},
	{"/api/v2/users/:user_id/activity", {GET = "getActivity"}},
}

---@param users sea.Users
---@param leaderboards sea.Leaderboards
---@param activity sea.UserActivityGraph
---@param connections sea.UserConnections
---@param badges sea.UserBadges
---@param dans sea.Dans
function UserApiResource:new(users, leaderboards, activity, connections, badges, dans)
	self.users = users
	self.leaderboards = leaderboards
	self.activity = activity
	self.connections = connections
	self.badges = badges
	self.dans = dans
end

---@param res web.IResponse
---@param ctx sea.RequestContext
---@return sea.User?
function UserApiResource:findUser(res, ctx)
	local id = positive_integer(ctx.path_params.user_id)
	if not id then
		JsonResponse.error(res, 400, "invalid_user_id", "User ID must be a positive integer")
		return
	end
	local user = self.users:getUser(id)
	if user:isAnon() then
		JsonResponse.error(res, 404, "user_not_found", "User does not exist")
		return
	end
	return user
end

---@param res web.IResponse
---@param ctx sea.RequestContext
---@return sea.User?
---@return sea.Leaderboard?
function UserApiResource:findUserLeaderboard(res, ctx)
	local user = self:findUser(res, ctx)
	if not user then return end
	return user, find_leaderboard(res, self.leaderboards, ctx.query.leaderboard_id or "1")
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getProfile(req, res, ctx)
	local user, lb = self:findUserLeaderboard(res, ctx)
	if not user or not lb then return end

	user.online = self.connections:isUserOnline(user.id)
	JsonResponse.send(res, UserProfile(self.leaderboards):getProfile(user, lb))
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getScores(req, res, ctx)
	local category = ctx.query.category or "top"
	if category ~= "top" and category ~= "first" and category ~= "recent" then
		return JsonResponse.error(res, 400, "invalid_category", "Category must be top, first or recent")
	end
	local user, lb = self:findUserLeaderboard(res, ctx)
	if not user or not lb then return end

	local scores = UserScores(self.leaderboards):getScores(lb, user.id, category)
	JsonResponse.send(res, {user_id = user.id, leaderboard_id = lb.id, category = category, scores = scores})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getActivity(req, res, ctx)
	local user = self:findUser(res, ctx)
	if not user then return end

	local days = self.activity:getPublicActivity(user.id, user.activity_timezone)
	JsonResponse.send(res, {user_id = user.id, days = days})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getUsers(req, res, ctx)
	local page = positive_integer(ctx.query.page or "1")
	if not page then
		return JsonResponse.error(res, 400, "invalid_page", "Page must be a positive integer")
	end
	local search = ctx.query.search or ""
	if search ~= "" and (not types.name(search) or search:find("%z")) then
		return JsonResponse.error(res, 400, "invalid_search", "Search must be a valid name fragment of up to 32 characters")
	end
	local per_page = 50
	local rows, total, pages, current = self.users:getPublicPage(page, per_page, search)
	---@type {id: integer, name: string, country_code: string, avatar: string}[]
	local users = {}
	for i, user in ipairs(rows) do
		users[i] = {id = user.id, name = user.name, country_code = user.country_code, avatar = user.avatar}
	end
	JsonResponse.send(res, {page = current, per_page = per_page, total_count = total, pages_count = pages, users = users})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getHistory(req, res, ctx)
	local user, lb = self:findUserLeaderboard(res, ctx)
	if not user or not lb then return end

	local history = self.leaderboards:getLeaderboardUserHistory(lb.id, user.id)
	JsonResponse.send(res, {user_id = user.id, leaderboard_id = lb.id, days = history and history:getDays() or {}})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getStats(req, res, ctx)
	local user, lb = self:findUserLeaderboard(res, ctx)
	if not user or not lb then return end

	local entry = self.leaderboards:getLeaderboardUser(lb.id, user.id)
	local stats = self.leaderboards:getPlayStats(lb, user.id, entry)
	JsonResponse.send(res, {
		user_id = user.id, leaderboard_id = lb.id,
		total_plays = stats.total_plays, play_time = stats.play_time,
		ranked_plays = entry and entry.ranked_plays,
	})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getBadges(req, res, ctx)
	local user = self:findUser(res, ctx)
	if not user then return end
	---@type sea.Badge[]
	local badges = {}
	for i, row in ipairs(self.badges:getUserBadges(user)) do
		badges[i] = row.badge
	end
	JsonResponse.send(res, {user_id = user.id, badges = badges})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getDans(req, res, ctx)
	local user = self:findUser(res, ctx)
	if not user then return end
	JsonResponse.send(res, {user_id = user.id, dans = self.dans:getBestUserDanClears(user)})
end

return UserApiResource
