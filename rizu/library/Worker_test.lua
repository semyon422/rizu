local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local TotalRating = require("sea.leaderboards.TotalRating")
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
			id = id, hash = hash, rating = rating, rating_pp = rating * 10, rating_rizu = 100 - rating, created_at = created_at,
		})
		chartplay.pass = pass ~= false -- the factory turns pass = false into true
		if not chartplay.pass then chartplay.rating_rizu = 200 end
		plays:create(chartplay)
	end
	play(1, "a", 20, 100) -- before the session, still #1 on "a"
	play(2, "a", 18, 1000)
	play(3, "b", 10, 100)
	play(4, "b", 15, 1000) -- takes #1 on "b"
	play(5, "b", 14, 1001) -- same chart, counted once
	play(6, "c", 30, 1002, false) -- a fail: #1 on "c", but not the best rating

	t:tdeq(worker:getSessionStats(1000), {plays = 4, firsts = 2, best_rating = 18, best_pp = 180, best_rizu = 86})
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

---@param t testing.T
function test.local_profile_by_played_inputmode(t)
	local worker = Worker({} --[[@as any]], LinuxFilesystem(), ".", {} --[[@as time.ITimer]])
	worker.db:load(":memory:")
	local factory = TestChartFactory()
	local models = worker.db.models
	models.chartdiffs:create(factory:createChartdiff({hash = "a", rate = 2, duration = 120}))
	models.chartdiffs:create(factory:createChartdiff({hash = "a", rate = 1, inputmode = "7key1scratch", duration = 120}))
	models.chartplays:create(factory:createChartplay({
		id = 1, hash = "a", rate = 2, rating_rizu = 30, accuracy = 0.015,
		rating_speed = 20, rating_jacks = 10, rating_technical = 5,
	}))
	models.chartplays:create(factory:createChartplay({
		id = 2, hash = "a", rate = 2, rating_rizu = 15, rating_stamina = 40,
	}))
	local fail = factory:createChartplay({id = 3, hash = "a", rate = 2, rating_rizu = 90, rating_speed = 100})
	fail.pass = false
	models.chartplays:create(fail)
	models.chartplays:create(factory:createChartplay({id = 4, hash = "a", rate = 1, rating_rizu = 80}))
	models.chartplays:create(factory:createChartplay({id = 5, hash = "a", rate = 2, user_id = 2, rating_rizu = 90}))

	t:tdeq(worker:getLocalProfile("4key"), {
		inputmode = "4key", play_count = 3, play_time = 180,
		accuracy = LeaderboardUser.normalizeAccuracy((0.015 + 19 * TotalRating.start_accuracy) / 20),
		rating = (30 / 20 + (1 + 2 + 0.5 + 0.25) / 4) / 2,
		skills = {speed = 1, stamina = 2, jacks = 0.5, technical = 0.25},
	})
	t:eq(worker:getLocalProfile("7key1scratch").play_time, 120)
	t:tdeq(worker:getLocalProfile("7key"), {
		inputmode = "7key", play_count = 0, play_time = 0, rating = 0, accuracy = 0,
		skills = {speed = 0, stamina = 0, jacks = 0, technical = 0},
	})
end

return test
