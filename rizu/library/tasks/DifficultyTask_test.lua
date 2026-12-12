local DifficultyTask = require("rizu.library.tasks.DifficultyTask")
local FakeTaskContext = require("rizu.library.tasks.FakeTaskContext")
local ChartsRepo = require("sea.chart.repos.ChartsRepo")
local Database = require("rizu.library.Database")
local LinuxFilesystem = require("fs.LinuxFilesystem")
local TestChartFactory = require("sea.chart.TestChartFactory")
local FunctionTimer = require("time.FunctionTimer")
local PreviewDiffcalc = require("chart.difficulty.PreviewDiffcalc")

local test = {}
local timer = FunctionTimer(function()
	return 0
end)

local function setup_db()
	local db = Database(LinuxFilesystem())
	db:load(":memory:")
	return db
end

function test.computeMissing(t)
	local db = setup_db()
	local chartsRepo = ChartsRepo(db.models, {"enps_diff"})

	local tcf = TestChartFactory()
	local res = tcf:create("4key", {
		{time = 0, column = 1},
		{time = 1, column = 2},
	})

	local hash = "test_hash"
	res.chartmeta.hash = hash
	res.chartmeta.created_at = 0
	res.chartmeta.computed_at = 0
	chartsRepo:createChartmeta(res.chartmeta)

	-- Verify it shows up as missing
	local missing = chartsRepo:getChartmetasMissingChartdiffs()
	t:eq(#missing, 1)

	local difficultyModel = {
		compute = function(_, diff, chart, rate)
			diff.enps_diff = 10.0
		end,
	}

	local chartdiffGenerator = {
		compute = function(_, chart, rate)
			local d = res.chartdiff
			d.rate = rate
			difficultyModel:compute(d, chart, rate)
			return d
		end,
	}
	local context = FakeTaskContext()
	context.charts[hash] = {res.chart}

	local task = DifficultyTask(difficultyModel, chartdiffGenerator, chartsRepo, context, timer,
		function(hash)
			return context:getChartsByHash(hash)
		end)

	task:computeMissing()

	-- Verify diff was created
	local diff = chartsRepo:selectDefaultChartdiff(hash, 1)
	t:assert(diff)
	t:eq(diff.enps_diff, 10.0)

	-- Verify missing is now empty
	missing = chartsRepo:getChartmetasMissingChartdiffs()
	t:eq(#missing, 0)

	db:unload()
end

function test.computeIncompleteFromPreview(t)
	local tcf = TestChartFactory()
	local res = tcf:create("4key", {
		{time = 0, column = 1},
		{time = 1, column = 2},
	})
	PreviewDiffcalc:compute({chart = res.chart, chartdiff = res.chartdiff})
	t:assert(#res.chartdiff.notes_preview > 0)

	---@type sea.Chartdiff
	local updated
	local chartsRepo = {
		getIncompleteChartdiffs = function()
			return {res.chartdiff}
		end,
		updateChartdiff = function(_, chartdiff)
			updated = chartdiff
		end,
	}

	---@type integer
	local notes_count
	local difficultyModel = {
		compute = function(_, diff, chart, rate)
			notes_count = #chart.notes:getLinkedNotes()
			diff.enps_diff = 10.0
		end,
	}

	local task = DifficultyTask(difficultyModel, {}, chartsRepo, FakeTaskContext(), timer, function()
		error("chart files must not be read")
	end)
	task:computeIncomplete(true)

	t:eq(notes_count, 2)
	t:eq(updated.enps_diff, 10.0)
end

function test.computeAllForcesCompleteChartdiffs(t)
	local tcf = TestChartFactory()
	local res = tcf:create("4key", {{time = 0, column = 1}, {time = 1, column = 2}})
	res.chartdiff.enps_diff = 1

	---@type sea.Chartdiff?
	local updated
	---@type boolean?
	local forced
	local chartsRepo = {
		getIncompleteChartdiffs = function()
			return {}
		end,
		getChartdiffs = function()
			return {res.chartdiff}
		end,
		updateChartdiff = function(_, chartdiff)
			updated = chartdiff
		end,
	}
	local difficultyModel = {
		compute = function(_, diff, _, _, force)
			forced = force
			diff.enps_diff = 20
		end,
	}
	local task = DifficultyTask(difficultyModel, {}, chartsRepo, FakeTaskContext(), timer, function()
		return {res.chart}
	end)

	t:eq(task:computeAll(), true)
	t:eq(forced, true)
	t:eq(assert(updated).enps_diff, 20)
end

function test.computeAllResumesFromSince(t)
	local db = setup_db()
	local chartsRepo = ChartsRepo(db.models, {"enps_diff"})
	local tcf = TestChartFactory()
	local res = tcf:create("4key", {{time = 0, column = 1}, {time = 1, column = 2}})

	-- Computed before the run began, and one a stopped run already recomputed.
	chartsRepo:createChartdiff(tcf:createChartdiff({id = 1, hash = "old", enps_diff = 1, computed_at = 10}))
	chartsRepo:createChartdiff(tcf:createChartdiff({id = 2, hash = "done", enps_diff = 2, computed_at = 30}))

	---@type string[]
	local computed = {}
	local difficultyModel = {
		compute = function(_, diff)
			table.insert(computed, diff.hash)
			diff.enps_diff = 99
		end,
	}
	local task = DifficultyTask(difficultyModel, {}, chartsRepo, FakeTaskContext(), timer, function()
		return {res.chart}
	end)

	t:eq(task:computeAll(20), true)
	t:tdeq(computed, {"old"}, "only the chartdiff computed before the run began is recomputed")

	local old = assert(chartsRepo:getChartdiff(1))
	t:eq(old.enps_diff, 99)
	t:assert(old.computed_at > 10, "a recomputed chartdiff is stamped, so the next start skips it")

	local done = assert(chartsRepo:getChartdiff(2))
	t:eq(done.enps_diff, 2)
	t:eq(done.computed_at, 30)

	db:unload()
end

function test.cancellation(t)
	local db = setup_db()
	local chartsRepo = ChartsRepo(db.models, {"enps_diff"})

	local tcf = TestChartFactory()

	-- Setup 5 charts
	for i = 1, 5 do
		local res = tcf:create("4key", {{time = 0, column = 1}})
		res.chartmeta.hash = "hash" .. i
		res.chartmeta.created_at = 0
		res.chartmeta.computed_at = 0
		chartsRepo:createChartmeta(res.chartmeta)
	end

	local difficultyModel = {compute = function() end}
	local chartdiffGenerator = {
		compute = function(_, _, rate)
			local res = tcf:create("4key", {{time = 0, column = 1}})
			res.chartdiff.rate = rate
			return res.chartdiff
		end,
	}
	local context = FakeTaskContext()
	-- Return true for shouldStop after 2 items
	local calls = 0
	function context:shouldStop()
		calls = calls + 1
		return calls > 2
	end

	context.getChartsByHash = function()
		return {tcf:create("4key", {{time = 0, column = 1}}).chart}
	end

	local task = DifficultyTask(difficultyModel, chartdiffGenerator, chartsRepo, context, timer,
		function(hash)
			return context:getChartsByHash(hash)
		end)
	task:computeMissing()

	-- Should have processed only 2 charts because check happens at start of loop
	-- and we return true on 3rd call.
	-- Let's check DB.
	local count = chartsRepo:countChartdiffs()
	t:eq(count, 2, "Should have only 2 diffs created before cancellation")

	db:unload()
end

return test
