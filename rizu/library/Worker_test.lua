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
function test.total_ratings_average_each_skillset_over_its_best_plays(t)
	local worker = Worker({} --[[@as any]], LinuxFilesystem(), ".", {} --[[@as time.ITimer]])
	worker.db:load(":memory:")
	local factory = TestChartFactory()
	local plays = worker.db.models.chartplays
	---@param id integer
	---@param hash string
	---@param rizu number
	---@param pass boolean?
	---@param pp number?
	---@param skillsets? {speed: number, stamina: number, jacks: number, technical: number}
	local function play(id, hash, rizu, pass, pp, skillsets)
		local sk = skillsets or {speed = 0, stamina = 0, jacks = 0, technical = 0}
		local chartplay = factory:createChartplay({
			id = id, hash = hash, rating_pp = pp or rizu * 10, rating_rizu = rizu,
			rating_speed = sk.speed, rating_stamina = sk.stamina,
			rating_jacks = sk.jacks, rating_technical = sk.technical,
		})
		chartplay.pass = pass ~= false
		plays:create(chartplay)
	end
	play(1, "a", 15, nil, nil, {speed = 10, stamina = 10, jacks = 10, technical = 10})
	play(2, "a", 12, nil, nil, {speed = 20, stamina = 20, jacks = 20, technical = 20})
	play(3, "b", 20, nil, nil, {speed = 40, stamina = 0, jacks = 0, technical = 0})
	play(4, "c", 30, false, nil, {speed = 100, stamina = 100, jacks = 100, technical = 100})
	play(5, "d", 1, nil, 300, {speed = 0, stamina = 30, jacks = 30, technical = 30}) -- the PP and Rizu rankings pick different plays of a chart

	-- Skillset totals over the best play of each chart, missing ones zero:
	-- speed (40+20+0)/20, stamina/jacks/technical (20+30+0)/20 each.
	t:tdeq(worker:getTotalRatings(), {
		pp = 300 + 200 * 0.95 + 150 * 0.95 ^ 2,
		rizu = (36 / 20 + (60 / 20 + 50 / 20 + 50 / 20 + 50 / 20) / 4) / 2,
	}, "overall and skillsets pick their own best passed play per chart")
end

return test
