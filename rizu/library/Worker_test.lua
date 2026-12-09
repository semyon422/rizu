local LinuxFilesystem = require("fs.LinuxFilesystem")
local TestChartFactory = require("sea.chart.TestChartFactory")
local Worker = require("rizu.library.Worker")

local test = {}

---@param t testing.T
function test.session_stats_count_plays_local_firsts_and_best_ratings(t)
	local worker = Worker({} --[[@as any]], LinuxFilesystem(), ".", {} --[[@as time.ITimer]])
	worker.db:load(":memory:")
	local factory = TestChartFactory()
	local plays = worker.db.models.chartplays
	---@param id integer
	---@param hash string
	---@param rating number
	---@param created_at integer
	---@param pass boolean?
	local function play(id, hash, rating, created_at, pass)
		local chartplay = factory:createChartplay({
			id = id, hash = hash, rating = rating, rating_pp = rating * 10, created_at = created_at,
		})
		chartplay.pass = pass ~= false -- the factory turns pass = false into true
		plays:create(chartplay)
	end
	play(1, "a", 20, 100) -- before the session, still #1 on "a"
	play(2, "a", 18, 1000)
	play(3, "b", 10, 100)
	play(4, "b", 15, 1000) -- takes #1 on "b"
	play(5, "b", 14, 1001) -- same chart, counted once
	play(6, "c", 30, 1002, false) -- a fail: #1 on "c", but not the best rating

	t:tdeq(worker:getSessionStats(1000), {plays = 4, firsts = 2, best_rating = 18, best_pp = 180})
	t:tdeq(worker:getSessionStats(5000), {plays = 0, firsts = 0})
end

---@param t testing.T
function test.total_ratings_average_the_best_rizu_rating_of_each_chart(t)
	local worker = Worker({} --[[@as any]], LinuxFilesystem(), ".", {} --[[@as time.ITimer]])
	worker.db:load(":memory:")
	local factory = TestChartFactory()
	local plays = worker.db.models.chartplays
	---@param id integer
	---@param hash string
	---@param rizu number
	---@param pass boolean?
	---@param pp number?
	local function play(id, hash, rizu, pass, pp)
		local chartplay = factory:createChartplay({
			id = id, hash = hash, rating_pp = pp or rizu * 10, rating_rizu = rizu,
		})
		chartplay.pass = pass ~= false
		plays:create(chartplay)
	end
	play(1, "a", 10)
	play(2, "a", 12)
	play(3, "b", 20)
	play(4, "c", 30, false)
	play(5, "d", 1, nil, 300) -- the PP and Rizu rankings pick different plays of a chart

	t:tdeq(worker:getTotalRatings(), {
		pp = 300 + 200 * 0.95 + 120 * 0.95 ^ 2,
		rizu = (20 + 12 + 1) / 20,
	}, "each total uses the best play by its own rating")
end

return test
