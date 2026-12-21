local find_leaderboard = require("sea.leaderboards.http.find_leaderboard")
local table_util = require("table_util")
local IResource = require("web.framework.IResource")
local JsonResponse = require("sea.shared.http.JsonResponse")
local http_util = require("web.http.util")
local json = require("web.json")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardDifftable = require("sea.leaderboards.LeaderboardDifftable")

---@class sea.LeaderboardsResource: web.IResource
---@operator call: sea.LeaderboardsResource
local LeaderboardsResource = IResource + {}

LeaderboardsResource.routes = {
	{"/leaderboards", {
		GET = "getLeaderboards",
	}},
	{"/api/v2/leaderboards/:leaderboard_id", {GET = "getLeaderboardJson"}},
	{"/api/v2/leaderboards", {
		GET = "getLeaderboardsJson",
	}},
	{"/leaderboards/create", {
		GET = "getCreateLeaderboard",
		POST = "createLeaderboard",
	}},
}

---@param leaderboards sea.Leaderboards
---@param views web.Views
function LeaderboardsResource:new(leaderboards, views)
	self.leaderboards = leaderboards
	self.views = views
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function LeaderboardsResource:getLeaderboardJson(req, res, ctx)
	local lb = find_leaderboard(res, self.leaderboards, ctx.path_params.leaderboard_id)
	if not lb then return end

	---@type table
	local board = table_util.sub(lb, {
		"id", "name", "description", "created_at", "rating_calc", "mode", "starts_at", "ends_at", "window_days",
		"nearest", "pass", "judges", "rate", "chartmeta_inputmode", "chartdiff_inputmode",
		"allow_custom", "allow_const", "allow_pause", "allow_reorder", "allow_modifiers",
		"allow_tap_only", "allow_free_timings", "allow_free_healths",
	})
	board.timings = lb.timings and {name = lb.timings.name, data = lb.timings.data}
	board.healths = lb.healths and {name = lb.healths.name, data = lb.healths.data}
	---@type integer[]
	local ids = {}
	for i, link in ipairs(lb.leaderboard_difftables) do
		ids[i] = link.difftable_id
	end
	board.difftable_ids = ids
	JsonResponse.send(res, board)
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function LeaderboardsResource:getLeaderboards(req, res, ctx)
	ctx.leaderboards = self.leaderboards:getLeaderboards()
	self.views:render_send(res, "sea/leaderboards/http/leaderboards.etlua", ctx, true)
end

---@param req web.IRequest
---@param res web.IResponse
function LeaderboardsResource:getLeaderboardsJson(req, res)
	---@type {id: integer, name: string, mode: sea.Gamemode, rating_calc: sea.RatingCalc}[]
	local boards = {}
	for i, lb in ipairs(self.leaderboards:getLeaderboards()) do
		boards[i] = {id = lb.id, name = lb.name, mode = lb.mode, rating_calc = lb.rating_calc}
	end
	JsonResponse.send(res, {leaderboards = boards})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function LeaderboardsResource:getCreateLeaderboard(req, res, ctx)
	ctx.leaderboard = Leaderboard()
	self.views:render_send(res, "sea/leaderboards/http/leaderboards_create.etlua", ctx, true)
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function LeaderboardsResource:createLeaderboard(req, res, ctx)
	local body_params, err = http_util.get_form(req)
	if not body_params then
		res.status = 400
		return
	end

	local lb = Leaderboard()

	lb.name = body_params.name
	lb.description = body_params.description

	lb.rating_calc = body_params.rating_calc

	lb.nearest = body_params.nearest
	lb.pass = body_params.pass == "on"
	lb.judges = body_params.judges
	lb.allow_custom = body_params.allow_custom == "on"
	lb.allow_const = body_params.allow_const == "on"
	lb.allow_pause = body_params.allow_pause == "on"
	lb.allow_reorder = body_params.allow_reorder == "on"
	lb.allow_modifiers = body_params.allow_modifiers == "on"
	lb.allow_tap_only = body_params.allow_tap_only == "on"
	lb.allow_free_timings = body_params.allow_free_timings == "on"
	lb.allow_free_healths = body_params.allow_free_healths == "on"
	lb.mode = body_params.mode
	lb.rate = json.decode_safe(body_params.rate) or "any"
	lb.chartmeta_inputmode = json.decode_safe(body_params.chartmeta_inputmode)
	lb.chartdiff_inputmode = json.decode_safe(body_params.chartdiff_inputmode)
	lb.timings = json.decode_safe(body_params.timings)
	lb.healths = json.decode_safe(body_params.healths)
	lb.starts_at = tonumber(body_params.starts_at)
	if body_params.window_days and body_params.window_days ~= "" then
		lb.window_days = tonumber(body_params.window_days) or 0
	end
	lb.ends_at = tonumber(body_params.ends_at)

	local difftable_ids = json.decode_safe(body_params.difftable_ids)
	if type(difftable_ids) ~= "table" then
		difftable_ids = {}
	end
	---@cast difftable_ids integer[]
	for _, id in ipairs(difftable_ids) do
		local lb_dt = LeaderboardDifftable()
		lb_dt.difftable_id = id
		table.insert(lb.leaderboard_difftables, lb_dt)
	end

	ctx.leaderboard = lb

	local valid, errs = lb:validate()
	if not valid then
		ctx.errors = errs
		self.views:render_send(res, "sea/leaderboards/http/leaderboards_create.etlua", ctx, true)
		return
	end

	local leaderboard, err = self.leaderboards:create(ctx.session_user, lb)
	if not leaderboard then
		ctx.errors = {err}
		self.views:render_send(res, "sea/leaderboards/http/leaderboards_create.etlua", ctx, true)
		return
	end

	res.status = 302
	res.headers:set("Location", "/leaderboards/" .. leaderboard.id)
end

return LeaderboardsResource
