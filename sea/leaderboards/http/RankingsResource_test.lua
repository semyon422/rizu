local User = require("sea.access.User")
local RankingsResource = require("sea.leaderboards.http.RankingsResource")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local Views = require("web.framework.page.Views")
local Router = require("web.framework.router.Router")
local Request = require("web.http.Request")
local Response = require("web.http.Response")
local ExtendedSocket = require("web.socket.ExtendedSocket")
local StringSocket = require("web.socket.StringSocket")
local etlua = require("web.etlua")
local json = require("web.json")

local UserConnections = require("sea.app.UserConnections")
local UserConnectionsRepo = require("sea.app.repos.UserConnectionsRepo")
local FakeSharedDict = require("web.nginx.FakeSharedDict")

local test = {}

---@param t testing.T
function test.rankings(t)
	local lb = Leaderboard()
	lb.id, lb.name, lb.rating_calc = 1, "Mania", "rizu"
	local row = LeaderboardUser()
	row.user_id, row.rank = 42, 7
	row.total_rating, row.rating_speed, row.total_accuracy = 19, 21, 0.02
	row.ranked_plays, row.total_plays = 10, 12
	local user = User()
	user.id, user.name, user.country_code = 42, "Player", "ru"
	user.avatar = "https://example.com/avatar.png"
	row.user = user
	local history_calls = 0
	local rows = {row}
	local leaderboards = {
		getLeaderboard = function(_, id) if id == 1 then return lb end end,
		getRanksForUsers = function() return {[42] = row} end,
		getLeaderboards = function() return {lb} end,
		getLeaderboardUsersCount = function(_, id, column)
			t:eq(id, 1)
			return column and 51 or #rows
		end,
		getLeaderboardUsersFull = function(_, id, limit, offset, column)
			t:eq(id, 1)
			t:eq(limit, 50)
			if column then t:eq(column, "rating_speed") end
			t:eq(offset, column and 50 or 0)
			return rows
		end,
		loadLeaderboardUsersHistory = function() history_calls = history_calls + 1 end,
	}
	local views = Views(etlua.autoload())
	local second = User()
	second.id, second.name = 43, "Newbie"
	local repo = {getUsersByIds = function(_, ids)
		if #ids == 0 then return {} end
		t:eq(#ids, 2)
		return {user, second}
	end}
	---@cast repo sea.UsersRepo
	local connections = UserConnections(UserConnectionsRepo(FakeSharedDict()), repo)
	connections:onConnect("first", 42)
	---@cast leaderboards sea.Leaderboards
	user.play_time, user.chartplays_count, user.chartmetas_count = 7200, 24, 15
	local users = {getPublicPage = function(_, page, per_page)
		t:eq(per_page, 50)
		return {user}, 51, 2, page
	end}
	---@cast users sea.Users
	local resource = RankingsResource(users, leaderboards, views, connections)
	local router = Router()
	router:route({resource})

	---@param path string
	---@param query {[string]: string}
	---@param status integer
	---@return any
	local function get(path, query, status)
		local socket = StringSocket()
		local req = Request(ExtendedSocket(socket))
		local res = Response(ExtendedSocket(socket))
		local r, params, methods = router:getResource(path)
		local ctx = {query = query, path_params = params, meta_tags = {}}
		assert(r and methods)
		r[methods.GET](r, req, res, ctx)
		t:eq(res.status, status)
		local body = assert(socket.remainder:match("\r\n\r\n(.*)"))
		if path == "/rankings" or path == "/online" then
			return body
		end
		t:eq(res.headers:get("Content-Type"), "application/json")
		return json.decode(body)
	end

	connections:onConnect("duplicate", 42)
	connections:onConnect("second", 43)
	connections:onConnect("guest")
	local online = get("/online", {}, 200)
	t:assert(online:find("2 signed in · 1 anonymous", 1, true))
	t:assert(online:find('href="/users/42"', 1, true))
	t:assert(online:find("https://example.com/avatar.png", 1, true))
	t:assert(online:find("#7", 1, true))
	t:assert(online:find("19.00 RR", 1, true))
	t:assert(online:find("24 plays", 1, true))
	t:assert(online:find("Unranked", 1, true))
	connections:onDisconnect("duplicate")
	connections:onDisconnect("second")
	connections:onDisconnect("first")
	t:assert(get("/online", {}, 200):find("0 signed in · 1 anonymous", 1, true))
	connections:onConnect("first", 42)

	local account_path = "/api/v2/rankings"
	for kind, expected in pairs({charts = 15, play_count = 24, play_time = 7200}) do
		local accounts = get(account_path, {type = kind, page = "2"}, 200)
		t:eq(accounts.type, kind)
		t:eq(accounts.entries[1].value, expected)
		t:eq(accounts.entries[1].rank, 51)
		t:eq(accounts.entries[1].user.id, 42)
		t:eq(accounts.entries[1].user.avatar, "https://example.com/avatar.png")
		t:eq(accounts.entries[1].user.activity_timezone, nil)
	end
	t:eq(get(account_path, {}, 200).type, "play_count")
	t:eq(get(account_path, {type = "rating"}, 400).error.code, "invalid_type")
	t:eq(get(account_path, {page = "-1"}, 400).error.code, "invalid_page")
	local account_html = get("/rankings", {ranking_type = "play_time", page = "2"}, 200)
	t:assert(account_html:find("#51", 1, true))
	t:assert(account_html:find("2h", 1, true))

	local path = "/api/v2/leaderboards/1/rankings"
	local result = get(path, {page = "3", skill = "speed"}, 200)
	t:eq(result.page, 2)
	t:eq(result.total_count, 51)
	t:eq(result.entries[1].rank, 51)
	t:eq(result.entries[1].rating, 21)
	t:eq(result.entries[1].user.online, true)
	t:eq(result.entries[1].user.avatar, "https://example.com/avatar.png")
	t:eq(result.entries[1].user.activity_timezone, nil)
	t:eq(history_calls, 0)

	result = get(path, {}, 200)
	t:eq(result.skill, "overall")
	t:eq(result.entries[1].rank, 7)
	t:eq(result.entries[1].rating, 19)
	t:eq(history_calls, 1)

	local body = get("/rankings", {skill = "speed", page = "2"}, 200)
	t:assert(body:find("#51", 1, true))
	t:assert(body:find("21.00", 1, true))

	local podium_body = get("/rankings", {}, 200)
	t:assert(podium_body:find("BIG UNIFIED REGISTRY OF RHYTHM GAME RECORDS (BURRGR)", 1, true))
	t:assert(podium_body:find("THAT GUY IS BETTER THAN YOU", 1, true))
	t:assert(podium_body:find("rankings-v2__podium-avatar", 1, true))
	t:assert(podium_body:find([[src="https://example.com/avatar.png"]], 1, true))

	user.avatar = ""
	local fallback_body = get("/rankings", {}, 200)
	t:assert(fallback_body:find("eu.ui-avatars.com/api/?name=Player", 1, true))

	rows = {}
	result = get(path, {}, 200)
	t:eq(result.page, 1)
	t:eq(result.pages_count, 0)
	t:assert(json.isArray(result.entries))
	t:eq(#result.entries, 0)

	t:eq(get(path, {page = "0"}, 400).error.code, "invalid_page")
	t:eq(get(path, {skill = "unknown"}, 400).error.code, "invalid_skill")
	lb.rating_calc = "pp"
	t:eq(get(path, {skill = "speed"}, 400).error.code, "invalid_skill")
	t:eq(get("/api/v2/leaderboards/2/rankings", {}, 404).error.code, "leaderboard_not_found")
	t:eq(get("/api/v2/leaderboards/1.5/rankings", {}, 400).error.code, "invalid_leaderboard_id")
end

return test
