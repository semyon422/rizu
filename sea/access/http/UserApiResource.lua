local IResource = require("web.framework.IResource")
local UserProfile = require("sea.access.UserProfile")
local UserScores = require("sea.access.UserScores")
local JsonResponse = require("sea.shared.http.JsonResponse")
local positive_integer = require("sea.shared.http.positive_integer")

---@class sea.access.http.UserApiResource: web.IResource
---@operator call: sea.access.http.UserApiResource
local UserApiResource = IResource + {}

UserApiResource.routes = {
	{"/api/v2/users/:user_id", {GET = "getProfile"}},
	{"/api/v2/users/:user_id/scores", {GET = "getScores"}},
	{"/api/v2/users/:user_id/activity", {GET = "getActivity"}},
}

---@param users sea.Users
---@param leaderboards sea.Leaderboards
---@param activity sea.UserActivityGraph
---@param connections sea.UserConnections
function UserApiResource:new(users, leaderboards, activity, connections)
	self.users = users
	self.leaderboards = leaderboards
	self.activity = activity
	self.connections = connections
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
---@return sea.Leaderboard?
function UserApiResource:findLeaderboard(res, ctx)
	local id = positive_integer(ctx.query.leaderboard_id or "1")
	if not id then
		JsonResponse.error(res, 400, "invalid_leaderboard_id", "Leaderboard ID must be a positive integer")
		return
	end
	local lb = self.leaderboards:getLeaderboard(id)
	if not lb then
		JsonResponse.error(res, 404, "leaderboard_not_found", "Leaderboard does not exist")
		return
	end
	return lb
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function UserApiResource:getProfile(req, res, ctx)
	local user = self:findUser(res, ctx)
	if not user then return end
	local lb = self:findLeaderboard(res, ctx)
	if not lb then return end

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
	local user = self:findUser(res, ctx)
	if not user then return end
	local lb = self:findLeaderboard(res, ctx)
	if not lb then return end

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

return UserApiResource
