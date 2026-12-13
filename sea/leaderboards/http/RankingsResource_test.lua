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
	row.user = user
	local history_calls = 0
	local rows = {row}
	local leaderboards = {
		getLeaderboard = function(_, id) if id == 1 then return lb end end,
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
	local connections = {isUserOnline = function(_, id) return id == 42 end}
	---@cast leaderboards sea.Leaderboards
	---@cast connections sea.UserConnections
	local resource = RankingsResource({} --[[@as sea.Users]], leaderboards, views, connections)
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
		if path == "/rankings" then
			return body
		end
		t:eq(res.headers:get("Content-Type"), "application/json")
		return json.decode(body)
	end

	local path = "/api/v2/leaderboards/1/rankings"
	local result = get(path, {page = "3", skill = "speed"}, 200)
	t:eq(result.page, 2)
	t:eq(result.total_count, 51)
	t:eq(result.entries[1].rank, 51)
	t:eq(result.entries[1].rating, 21)
	t:eq(result.entries[1].user.online, true)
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
