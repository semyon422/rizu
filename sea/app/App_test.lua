local App = require("sea.app.App")
local LeaderboardsResource = require("sea.leaderboards.http.LeaderboardsResource")
local Router = require("web.framework.router.Router")
local Request = require("web.http.Request")
local Response = require("web.http.Response")
local ExtendedSocket = require("web.socket.ExtendedSocket")
local StringSocket = require("web.socket.StringSocket")
local json = require("web.json")

local test = {}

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
	local function request(path, method, status, code)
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

	local _, result = request("/api/v2/leaderboards", "GET", 200)
	t:tdeq(result.leaderboards, {{id = 7, name = "Test", mode = "mania", rating_calc = "rizu"}})
	request("/api/v2/missing", "GET", 404, "not_found")
	local res = request("/api/v2/test", "POST", 405, "method_not_allowed")
	t:eq(res.headers:get("Allow"), "GET")
	request("/api/v2/test", "GET", 500, "internal_error")
end

return test
