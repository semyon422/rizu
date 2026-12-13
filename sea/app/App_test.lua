local App = require("sea.app.App")
local LeaderboardsResource = require("sea.leaderboards.http.LeaderboardsResource")
local Router = require("web.framework.router.Router")
local Request = require("web.http.Request")
local Response = require("web.http.Response")
local ExtendedSocket = require("web.socket.ExtendedSocket")
local StringSocket = require("web.socket.StringSocket")
local json = require("web.json")
local Chartplayview = require("sea.chart.Chartplayview")
local UserApiResource = require("sea.access.http.UserApiResource")
local User = require("sea.access.User")
local UserActivityGraph = require("sea.activity.UserActivityGraph")
local Leaderboard = require("sea.leaderboards.Leaderboard")

local test = {}

---@param t testing.T
---@param router web.Router
local function api_client(t, router)
	local app = {
		router = router,
		domain = {
			users = {getSession = function() end, getUser = function() end},
			user_connections = {getOnlineCount = function() return 0 end},
		},
		getVersion = function() return "test" end,
		handleSession = function() end,
	}
	---@cast app sea.App

	---@param path string
	---@param method web.HttpMethod
	---@param status integer
	---@param code string?
	---@return web.Response
	---@return table
	return function(path, method, status, code)
		local socket = StringSocket()
		local req = Request(ExtendedSocket(socket))
		req.uri, req.method = path, method
		local res = Response(ExtendedSocket(socket))
		App.handleRequest(app, req, res, "127.0.0.1", 80)
		t:eq(res.status, status)
		t:eq(res.headers:get("Content-Type"), "application/json")
		local body = assert(socket.remainder:match("\r\n\r\n(.*)"))
		t:eq(tonumber(res.headers:get("Content-Length")), #body)
		local result = json.decode(body)
		if code then
			t:eq(result.error.code, code)
		end
		t:eq(body:find("private details", 1, true), nil)
		return res, result
	end
end

---@param t testing.T
function test.api_responses(t)
	local router = Router()
	local board = {id = 7, name = "Test", mode = "mania", rating_calc = "rizu", internal = true}
	local leaderboards = {getLeaderboards = function() return {board} end}
	---@cast leaderboards sea.Leaderboards
	router:route({LeaderboardsResource(leaderboards, {} --[[@as web.Views]]), {
		routes = {{"/api/v2/test", {GET = "fail"}}},
		fail = function() error("private details") end,
	}})
	local request = api_client(t, router)
	local _, result = request("/api/v2/leaderboards", "GET", 200)
	t:tdeq(result.leaderboards, {{id = 7, name = "Test", mode = "mania", rating_calc = "rizu"}})
	request("/api/v2/missing", "GET", 404, "not_found")
	local res = request("/api/v2/test", "POST", 405, "method_not_allowed")
	t:eq(res.headers:get("Allow"), "GET")
	request("/api/v2/test", "GET", 500, "internal_error")
end

---@param t testing.T
function test.user_api(t)
	local user = User()
	user.id, user.name, user.created_at = 42, "Player", 123
	user.discord = "private details"
	local users = {getUser = function(_, id) return id == user.id and user or User() end}
	local board = Leaderboard()
	board.id = 1
	local play = Chartplayview()
	play.chartplay_id, play.rating, play.accuracy = 7, 18.5, 0.02
	play.judges, play.modifiers = {10, 0}, {}
	play.replay_hash = "private details"
	local leaderboards = {
		getLeaderboard = function(_, id) if id == board.id then return board end end,
		getLeaderboardUser = function() end,
		getBestChartplaysFull = function() return {} end,
		getRecentChartplaysFull = function() return {play} end,
	}
	local activity_repo = {getUserActivityDays = function()
		return {{year = 2026, month = 1, day = 2, count = 3, timezone = 4}}
	end}
	local connections = {isUserOnline = function(_, id) return id == user.id end}
	---@cast users sea.Users
	---@cast leaderboards sea.Leaderboards
	---@cast activity_repo sea.ActivityRepo
	---@cast connections sea.UserConnections
	local router = Router()
	router:route({UserApiResource(users, leaderboards, UserActivityGraph(activity_repo), connections)})
	local request = api_client(t, router)
	local path = "/api/v2/users/42"
	local _, profile = request(path, "GET", 200)
	t:eq(profile.name, "Player")
	t:eq(profile.online, true)
	t:eq(profile.leaderboard_id, 1)
	t:eq(profile.discord, nil)
	local _, result = request(path .. "/scores?category=recent", "GET", 200)
	t:eq(result.category, "recent")
	t:eq(result.scores[1].id, 7)
	t:eq(result.scores[1].rating, 18.5)
	t:eq(result.scores[1].replay_hash, nil)
	local _, best = request(path .. "/scores", "GET", 200)
	t:eq(best.category, "top")
	t:assert(json.isArray(best.scores))
	t:eq(#best.scores, 0)
	local _, activity = request(path .. "/activity", "GET", 200)
	t:tdeq(activity.days, {{date = "2026-01-02", count = 3}})

	request("/api/v2/users/0", "GET", 400, "invalid_user_id")
	request("/api/v2/users/43/activity", "GET", 404, "user_not_found")
	request(path .. "?leaderboard_id=1.5", "GET", 400, "invalid_leaderboard_id")
	request(path .. "/scores?leaderboard_id=2", "GET", 404, "leaderboard_not_found")
	request(path .. "/scores?category=bad", "GET", 400, "invalid_category")
end

return test
