local LibraryTestContext = require("rizu.library.LibraryTestContext")
local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")
local ChartplayHitsRepo = require("rizu.library.repos.ChartplayHitsRepo")
local ScoreTask = require("rizu.library.tasks.ScoreTask")
local DifficultyModel = require("chart.difficulty.DifficultyModel")

local test = {}

---@param t testing.T
function test.empty_library_has_no_chartfiles(t)
	local ctx = LibraryTestContext()

	t:eq(ctx.lib:hasChartfilesAsync(), false)
	ctx:cleanup()
end

---@param t testing.T
function test.library_with_chartfile_has_chartfiles(t)
	local ctx = LibraryTestContext()
	local location = ctx.lib.database.models.locations:create({
		name = "Test", path = "/test", is_relative = false, is_internal = false,
	})
	ctx.lib.database.models.chartfile_sets:create({
		id = 1, location_id = location.id, name = "Set", modified_at = 0, is_file = false,
	})
	ctx.lib.database.models.chartfiles:create({set_id = 1, name = "chart.osu", modified_at = 0})

	t:eq(ctx.lib:hasChartfilesAsync(), true)
	ctx:cleanup()
end

---@param t testing.T
function test.happy_path(t)
	local ctx = LibraryTestContext()

	-- Trigger a simple task using the fluent API
	ctx.lib:addTask(function()
		local tc = ctx.lib.worker.processor.taskContext
		tc:startStage("hashing", 10)
		ctx:advanceTime(1)
		tc:advance(5, "halfway")
		tc:report("halfway")
		tc:finish()
	end)

	ctx:process()

	-- Verify progress metrics via injected time
	local hashingUpdate = nil
	for _, update in ipairs(ctx.statusUpdates) do
		if update.stage == "hashing" and update.current == 5 then
			hashingUpdate = update
		end
	end

	t:assert(hashingUpdate, "Should have received hashing update with current=5")
	---@cast hashingUpdate -?
	t:eq(hashingUpdate.itemsPerSecond, 5)
	t:eq(hashingUpdate.eta, 1)
	t:eq(ctx.lib.status.stage, "idle")

	ctx:cleanup()
end

---@param t testing.T
function test.observability_sequence(t)
	local ctx = LibraryTestContext()

	-- Mock a multi-stage flow
	ctx.lib:addTask(function()
		local tc = ctx.lib.worker.processor.taskContext
		tc:startStage("scanning", 100)
		tc:finish()
		tc:startStage("hashing", 50)
		tc:finish()
	end)

	ctx:process()

	local stages = {}
	for _, u in ipairs(ctx.statusUpdates) do
		table.insert(stages, u.stage)
	end

	-- Sequence should be: scanning -> idle -> hashing -> idle
	t:tdeq(stages, {"scanning", "idle", "hashing", "idle"})

	ctx:cleanup()
end

---@param t testing.T
function test.filesystem_corrupted(t)
	local ctx = LibraryTestContext()

	-- Inject a failing fs.read into the existing context
	local original_read = ctx.fs.read
	function ctx.fs:read(path)
		if path:find("%.sql$") then return original_read(self, path) end
		return nil, "Read permission denied"
	end

	local chartfile = {
		path = "junk.sph",
		name = "junk.sph",
		hash = "junk",
	}

	-- Attempt a task that requires reading
	ctx.lib:addTask(function()
		local processor = ctx.lib.worker.processor
		processor.hashingTask:processChartfile(chartfile, "")
		-- Explicitly report to sync status
		processor.taskContext:report()
	end)

	ctx:process()

	t:eq(ctx.lib.status.errorCount, 1)

	-- Check library errors
	local found = false
	for _, err in ipairs(ctx.lib.errors) do
		-- The error might be wrapped in traceback or HashingTask prefix
		if err:find("Read permission denied") or err:find("junk%.sph") then
			found = true
			break
		end
	end
	t:assert(found, "Error message should be recorded in Library.errors")

	ctx:cleanup()
end

---@param t testing.T
function test.main_and_worker_databases_are_isolated_from_userdata(t)
	local ctx = LibraryTestContext()
	for _, db in ipairs({ctx.lib.database, ctx.lib.worker.db}) do
		local database_info = db.db:query("PRAGMA database_list")
		t:eq(database_info[1].file, "")
	end
	ctx:cleanup()
end

---@param t testing.T
function test.hits_update_once_per_version(t)
	local ctx = LibraryTestContext()
	local settings = Settings.createConfig(FakeFilesystem())
	local calls = 0
	local completed = false
	ctx.lib.worker.computeMissingHits = function()
		calls = calls + 1
		return completed
	end

	-- A stopped update leaves the version, so the next start goes on.
	ctx.lib:updateHits(settings)
	ctx:process()
	t:eq(calls, 1)
	t:eq(settings:getNumber(Settings.keys.scores.hits_version), 0)

	completed = true
	ctx.lib:updateHits(settings)
	ctx:process()
	t:eq(calls, 2)
	t:eq(settings:getNumber(Settings.keys.scores.hits_version), ChartplayHitsRepo.hits_version)

	-- Done for this version: nothing to do at the next start.
	ctx.lib:updateHits(settings)
	ctx:process()
	t:eq(calls, 2)
	ctx:cleanup()
end

---@param t testing.T
function test.scores_recompute_once_per_version_and_resume(t)
	local ctx = LibraryTestContext()
	local settings = Settings.createConfig(FakeFilesystem())
	local keys = Settings.keys.scores
	---@type (integer?)[]
	local sinces = {}
	local completed = false
	ctx.lib.worker.recomputeChartplays = function(_, since)
		table.insert(sinces, since)
		return completed
	end

	-- A checkpoint from the previous formula must not skip plays it already processed.
	settings:setNumber(keys.recompute_version, ScoreTask.version - 1)
	settings:setNumber(keys.recompute_since, 1)
	ctx.lib:updateScores(settings)
	ctx:process()
	local since = settings:getNumber(keys.recompute_since)
	t:assert(since > 1)
	t:eq(settings:getNumber(keys.recompute_version), ScoreTask.version)
	t:tdeq(sinces, {since})
	t:eq(settings:getNumber(keys.compute_version), 0)

	completed = true
	ctx.lib:updateScores(settings)
	ctx:process()
	t:tdeq(sinces, {since, since})
	t:eq(settings:getNumber(keys.compute_version), ScoreTask.version)
	t:eq(settings:getNumber(keys.recompute_since), 0)

	-- Done for this version: nothing to do at the next start.
	ctx.lib:updateScores(settings)
	ctx:process()
	t:eq(#sinces, 2)
	ctx:cleanup()
end

---@param t testing.T
function test.difficulties_recompute_once_per_version_and_resume(t)
	local ctx = LibraryTestContext()
	local settings = Settings.createConfig(FakeFilesystem())
	local keys = Settings.keys.scores
	---@type (integer?)[]
	local sinces = {}
	local completed = false
	ctx.lib.worker.computeAllDifficulties = function(_, since)
		table.insert(sinces, since)
		return completed
	end

	-- A stopped run goes on at the next start from when the first one began.
	ctx.lib:updateDifficulties(settings)
	ctx:process()
	local since = settings:getNumber(keys.difficulty_since)
	t:assert(since > 0)
	t:tdeq(sinces, {since})
	t:eq(settings:getNumber(keys.difficulty_version), 0, "a stopped run leaves the version alone")

	completed = true
	ctx.lib:updateDifficulties(settings)
	ctx:process()
	t:tdeq(sinces, {since, since})
	t:eq(settings:getNumber(keys.difficulty_version), DifficultyModel.version)
	t:eq(settings:getNumber(keys.difficulty_since), 0)

	ctx.lib:updateDifficulties(settings)
	ctx:process()
	t:eq(#sinces, 2, "done for this version")
	ctx:cleanup()
end

---@param ctx rizu.library.LibraryTestContext
---@return integer[] scanned
---@return {location_id: integer, stopped: boolean, failed: boolean}[] ended
local function fakeScans(ctx)
	local scanned, ended = {}, {}
	ctx.lib.worker.computeLocation = function(_, path, location_id)
		table.insert(scanned, location_id)
	end
	ctx.lib.onLocationScanned:add(function(event) table.insert(ended, event) end)
	return scanned, ended
end

---@param t testing.T
function test.location_scans_are_queued_once_and_cancelled_by_location(t)
	local ctx = LibraryTestContext()
	local lib = ctx.lib
	local scanned, ended = fakeScans(ctx)

	lib:computeLocation(nil, 1)
	lib:computeLocation(nil, 2)
	lib:computeLocation(nil, 1)
	lib:computeLocation(nil, 3)
	t:eq(lib:getLocationScan(1), "queued")
	t:eq(#lib.tasks, 3)
	lib:cancelLocationScan(2)
	t:eq(lib:getLocationScan(2), nil)

	ctx:process()

	t:tdeq(scanned, {1, 3})
	t:tdeq(ended, {{location_id = 1, stopped = false, failed = false}, {location_id = 3, stopped = false, failed = false}})
	t:eq(lib:getLocationScan(1), nil)
	ctx:cleanup()
end

---@param t testing.T
function test.stopping_a_scan_does_not_stop_the_next_one(t)
	local ctx = LibraryTestContext()
	local lib = ctx.lib
	local worker = lib.worker
	local scanned, ended = fakeScans(ctx)
	local stop_seen ---@type boolean?
	worker.computeLocation = function(_, path, location_id)
		table.insert(scanned, location_id)
		if location_id == 1 then
			t:eq(lib:getLocationScan(1), "running")
			lib:cancelLocationScan(1)
			worker.processor.needStop = worker.needStop -- what checkProgress does mid-task
		else
			stop_seen = worker.processor.needStop or worker.needStop
		end
	end

	lib:computeLocation(nil, 1)
	lib:computeLocation(nil, 2)
	ctx:process()

	t:tdeq(scanned, {1, 2})
	t:eq(stop_seen, false)
	t:tdeq(ended, {{location_id = 1, stopped = true, failed = false}, {location_id = 2, stopped = false, failed = false}})
	ctx:cleanup()
end

---@param t testing.T
function test.failed_task_does_not_stop_the_queue(t)
	local ctx = LibraryTestContext()
	local lib = ctx.lib
	local scanned, ended = fakeScans(ctx)
	local failures = {}
	lib.onTaskFailed:add(function(event) table.insert(failures, event) end)
	lib.worker.computeLocation = function(_, path, location_id)
		table.insert(scanned, location_id)
		if location_id == 1 then
			lib.worker.processor.taskContext:startStage("hashing", 10)
			error("disk I/O error")
		end
	end

	lib:computeLocation(nil, 1)
	lib:computeLocation(nil, 2)
	ctx:process()

	t:tdeq(scanned, {1, 2})
	t:eq(lib.isProcessing, false)
	t:eq(lib.status.stage, "idle")
	t:eq(#failures, 1)
	t:eq(failures[1].location_id, 1)
	t:assert(failures[1].error:find("disk I/O error", 1, true))
	t:tdeq(ended, {
		{location_id = 1, stopped = false, failed = true},
		{location_id = 2, stopped = false, failed = false},
	})
	ctx:cleanup()
end

return test
