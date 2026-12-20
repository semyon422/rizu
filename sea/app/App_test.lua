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
local LeaderboardUserHistory = require("sea.leaderboards.LeaderboardUserHistory")
local Dans = require("sea.dan.Dans")
local Users = require("sea.access.Users")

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
	local board = {
		id = 7, name = "Test", mode = "mania", rating_calc = "rizu",
		allow_pause = false, rate = {min = 1, max = 2},
		leaderboard_difftables = {{difftable_id = 4, id = 98}}, internal = "private details",
	}
	local leaderboards = {
		getLeaderboards = function() return {board} end,
		getLeaderboard = function(_, id) if id == board.id then return board end end,
	}
	---@cast leaderboards sea.Leaderboards
	router:route({LeaderboardsResource(leaderboards, {} --[[@as web.Views]]), {
		routes = {{"/api/v2/test", {GET = "fail"}}},
		fail = function() error("private details") end,
	}})
	local request = api_client(t, router)
	local _, result = request("/api/v2/leaderboards", "GET", 200)
	t:tdeq(result.leaderboards, {{id = 7, name = "Test", mode = "mania", rating_calc = "rizu"}})
	local _, details = request("/api/v2/leaderboards/7", "GET", 200)
	t:eq(details.allow_pause, false)
	t:eq(details.rate.max, 2)
	t:tdeq(details.difftable_ids, {4})
	request("/api/v2/leaderboards/0", "GET", 400, "invalid_leaderboard_id")
	request("/api/v2/leaderboards/8", "GET", 404, "leaderboard_not_found")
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
	local repo = {
		getUser = function(_, id) if id == user.id then return user end end,
		getUsersCount = function(_, search) return search == "Play" and 51 or 0 end,
		getPublicUsers = function(_, search, metric, limit, offset)
			t:eq(limit, 50)
			if search == "Play" then
				t:eq(offset, 50)
				return {user}
			end
			return {}
		end,
	}
	local users = Users(repo --[[@as sea.UsersRepo]], nil --[[@as any]], nil --[[@as any]])
	local history = LeaderboardUserHistory()
	history.updated_at = 90 * 86400
	history.total_accuracy, history.total_rating, history.rank = {}, {}, {}
	for i = 1, history.size do
		local slot = history:getIndex(i)
		history.rank[slot], history.total_rating[slot], history.total_accuracy[slot] = i, 100 - i, 0.01
	end
	local badges = {getUserBadges = function() return {{badge = "summer_event_2025_winner", user_id = 42}} end}
	local clears = {getUserDanClears = function()
		return {{dan_id = 1, time = 10, rate = 1}, {dan_id = 2, time = 20, rate = 1.1}}
	end}
	local dans = Dans(nil --[[@as any]], clears --[[@as sea.DanClearsRepo]])
	local board = Leaderboard()
	board.id = 1
	local play = Chartplayview()
	play.chartplay_id, play.rating, play.accuracy = 7, 18.5, 0.02
	play.judges, play.modifiers = {10, 0}, {}
	play.replay_hash = "private details"
	local leaderboards = {
		getLeaderboard = function(_, id) if id == board.id then return board end end,
		getLeaderboardUser = function() end,
		getLeaderboardUserHistory = function() return history end,
		getPlayStats = function(_, lb, id)
			t:eq(lb.id, 1)
			t:eq(id, 42)
			return {total_plays = 5, play_time = 600}
		end,
		getBestChartplaysFull = function() return {} end,
		getRecentChartplaysFull = function() return {play} end,
	}
	local activity_repo = {getUserActivityDays = function()
		return {{year = 2026, month = 1, day = 2, count = 3, timezone = 4}}
	end}
	local connections = {isUserOnline = function(_, id) return id == user.id end}
	---@cast badges sea.UserBadges
	---@cast leaderboards sea.Leaderboards
	---@cast activity_repo sea.ActivityRepo
	---@cast connections sea.UserConnections
	local router = Router()
	router:route({UserApiResource(users, leaderboards, UserActivityGraph(activity_repo), connections, badges, dans)})
	local request = api_client(t, router)
	local _, list = request("/api/v2/users?search=Play&page=5", "GET", 200)
	t:eq(list.page, 2)
	t:eq(list.total_count, 51)
	t:tdeq(list.users, {{id = 42, name = "Player", country_code = "xd", avatar = ""}})
	local _, empty = request("/api/v2/users?search=missing", "GET", 200)
	t:assert(json.isArray(empty.users))
	t:eq(empty.pages_count, 0)
	request("/api/v2/users?page=0", "GET", 400, "invalid_page")
	request("/api/v2/users?search=" .. string.rep("a", 33), "GET", 400, "invalid_search")
	request("/api/v2/users?search=a%00b", "GET", 400, "invalid_search")
	request("/api/v2/users?search=%FF", "GET", 400, "invalid_search")
	local path = "/api/v2/users/42"
	local _, timeline = request(path .. "/history", "GET", 200)
	t:eq(#timeline.days, 90)
	t:eq(timeline.days[1].date, "1970-01-02")
	t:eq(timeline.days[1].rank, 90)
	t:eq(timeline.days[90].date, "1970-04-01")
	t:eq(timeline.days[90].rating, 99)
	t:aeq(timeline.days[90].accuracy, 0.9986, 0.001)
	leaderboards.getLeaderboardUserHistory = function() end
	local _, missing = request(path .. "/history", "GET", 200)
	t:assert(json.isArray(missing.days))
	t:eq(#missing.days, 0)
	local _, stats = request(path .. "/stats", "GET", 200)
	t:eq(stats.total_plays, 5)
	t:eq(stats.play_time, 600)
	local _, awards = request(path .. "/badges", "GET", 200)
	t:tdeq(awards.badges, {"summer_event_2025_winner"})
	local _, peaks = request(path .. "/dans", "GET", 200)
	t:eq(#peaks.dans, 1)
	t:eq(peaks.dans[1].dan_id, 2)
	t:eq(peaks.dans[1].rate, 1.1)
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
