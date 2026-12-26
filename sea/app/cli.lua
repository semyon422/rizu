-- Server maintenance CLI: ./sea-cli <command> [args...]
-- Builds the domain directly instead of sea.app.App, which needs OpenResty (ngx) for NATS and
-- sockets and so cannot load under plain luajit. Replays are recomputed in-process with
-- sea.compute.ReplayComputer, the same code the compute worker runs.
local pkg = require("aqua.pkg")

pkg.import_lua()

require("pkg_config")

local json = require("web.json")
local io_util = require("io_util")
local table_util = require("table_util")
local stbl = require("stbl")
local time_util = require("time_util")
local ComputeContext = require("sea.compute.ComputeContext")
local ActivityTimezones = require("sea.activity.ActivityTimezones")

-- lua-nginx-module bug fix
coroutine.wrap = require("icc.co").wrap

local LjsqliteDatabase = require("rdb.db.LjsqliteDatabase")
local ServerSqliteDatabase = require("sea.storage.server.ServerSqliteDatabase")
local LinuxFilesystem = require("fs.LinuxFilesystem")
local SharedMemory = require("web.nginx.SharedMemory")
local Repos = require("sea.app.Repos")
local Domain = require("sea.app.Domain")
local ReplayComputer = require("sea.compute.ReplayComputer")
local ComputeVersion = require("sea.compute.ComputeVersion")
local app_config = require("server-state.app_config")

---@type sea.ServerSqliteDatabase
local db = ServerSqliteDatabase(LjsqliteDatabase())
db.path = os.getenv("RIZU_SERVER_DB") or db.path
db:open()

local repos = Repos(db.models, SharedMemory())
local domain = Domain(repos, app_config, LinuxFilesystem(), ReplayComputer(), ComputeVersion.current())

local charts_repo = repos.charts_repo
local chartplays = domain.chartplays
local compute_tasks = domain.compute_tasks
local charts_computer = domain.charts_computer
local leaderboards = domain.leaderboards

---Ids of chartplays in a compute state computed at or before a time, snapshotted before any
---recomputing: recomputing writes computed_at = now, which can still be <= the snapshot time
---within the same second and would select the same plays again.
---@param computed_at integer
---@param state sea.ComputeState
---@return integer[]
local function snapshot_chartplay_ids(computed_at, state)
	local ids = {}
	local offset = 0
	local batch = charts_computer:getChartplaysComputed(computed_at, state, 100, offset)
	while #batch > 0 do
		for _, chartplay in ipairs(batch) do
			table.insert(ids, chartplay.id)
		end
		offset = offset + #batch
		batch = charts_computer:getChartplaysComputed(computed_at, state, 100, offset)
	end
	return ids
end

local function run_chartplays(task)
	local ids = snapshot_chartplay_ids(task.created_at, task.state)

	local start_time = os.clock()
	local count = 0
	for i = 1, #ids, 10 do
		local batch_count = math.min(10, #ids - i + 1)
		for j = i, i + batch_count - 1 do
			local chartplay = charts_repo:getChartplay(ids[j])
			if chartplay then
				local ret, err = charts_computer:computeChartplay(chartplay)
				if not ret then
					print(("chartplay %d: %s"):format(ids[j], err))
				end
			end
		end

		count = count + batch_count
		task = compute_tasks:step(task, batch_count)
		print(("%s / %0.2f rps - %s / %s - %0.2f%%"):format(
			time_util.format(os.clock() - start_time),
			count / math.max(os.clock() - start_time, 0.001),
			task.current,
			task.total,
			task.total > 0 and task.current / task.total * 100 or 100
		))
	end
end

local function run_total_rating(task)
	local lbs = domain.leaderboards:getLeaderboards()
	local users = domain.users:getUsers()

	for i, user in ipairs(users) do
		for _, lb in ipairs(lbs) do
			leaderboards:updateLeaderboardUser(lb, user.id, true)
			task = compute_tasks:step(task, 1)
		end
		print(i)
	end
end

---@param total integer
---@param current integer
local function print_progress(total, current)
	print(("%d / %d - %0.2f%%"):format(current, total, total > 0 and current / total * 100 or 100))
end

---Recomputes the chartplays with the given ids. Returns the number of failures.
---@param ids integer[]
---@return integer
local function recompute_chartplays(ids)
	local failed = 0
	for i, id in ipairs(ids) do
		local chartplay = charts_repo:getChartplay(id)
		if chartplay then
			local ret, err = charts_computer:computeChartplay(chartplay)
			if not ret then
				failed = failed + 1
				print(("chartplay %d failed: %s"):format(id, err))
			end
		end
		if i % 10 == 0 or i == #ids then
			print_progress(#ids, i)
		end
	end
	print(("chartplays: %d recomputed, %d failed"):format(#ids - failed, failed))
	return failed
end

---Recomputes the chartdiffs with the given ids. Returns the number of failures.
---@param ids integer[]
---@return integer
local function recompute_chartdiffs(ids)
	local failed = 0
	for i, id in ipairs(ids) do
		local chartdiff = charts_repo:getChartdiff(id)
		if chartdiff then
			local ret, err = charts_computer:computeChartdiff(chartdiff)
			if not ret then
				failed = failed + 1
				print(("chartdiff %d failed: %s"):format(id, err))
			end
		end
		if i % 10 == 0 or i == #ids then
			print_progress(#ids, i)
		end
	end
	print(("chartdiffs: %d recomputed, %d failed"):format(#ids - failed, failed))
	return failed
end

---Users whose cached leaderboard values can be stale for a leaderboard: owners of its
---existing leaderboard_users rows and of any chartplay. Sorted, without duplicates.
---@param lb sea.Leaderboard
---@return integer[]
local function leaderboard_candidate_user_ids(lb)
	---@type {[integer]: boolean}
	local seen = {}
	local ids = {}
	---@param user_id integer?
	local function add(user_id)
		if user_id and not seen[user_id] then
			seen[user_id] = true
			table.insert(ids, user_id)
		end
	end
	for _, lb_user in ipairs(repos.leaderboards_repo:getLeaderboardUsersAll(lb.id)) do
		add(lb_user.user_id)
	end
	for _, chartplay in ipairs(db.models.chartplays:select({}, {columns = {"user_id"}, group = {"user_id"}})) do
		add(chartplay.user_id)
	end
	table.sort(ids)
	return ids
end

---Rebuilds the cached values of one leaderboard from its chartplays: per-user total rating,
---accuracy and play counts, then ranks, then the current history slots. Users with no ranked
---play in the leaderboard and no existing row are skipped instead of getting a zero row.
---@param lb sea.Leaderboard
---@return integer updated
local function update_leaderboard(lb)
	local updated = 0
	local user_ids = leaderboard_candidate_user_ids(lb)
	for i, user_id in ipairs(user_ids) do
		local existing = repos.leaderboards_repo:getLeaderboardUser(lb.id, user_id)
		if existing or repos.leaderboards_repo:getRankedChartplaysCount(lb, user_id) > 0 then
			leaderboards:updateLeaderboardUser(lb, user_id, true)
			updated = updated + 1
		end
		if i % 10 == 0 or i == #user_ids then
			print_progress(#user_ids, i)
		end
	end
	leaderboards:updateRanks(lb)
	leaderboards:updateHistories(os.time(), lb)
	print(("leaderboard %d (%s): %d users updated"):format(lb.id, lb.name, updated))
	return updated
end

local cmds = {}

function cmds.run(id)
	id = assert(tonumber(id))
	local task = assert(compute_tasks:getComputeTask(id))
	if task.target == "chartplays" then
		run_chartplays(task)
	elseif task.target == "total_rating" then
		run_total_rating(task)
	end

	print("done")
end

function cmds.start_chartplays(state)
	assert(state)
	local time = os.time()
	local total = charts_computer:getChartplaysComputedCount(time, state)
	local task = compute_tasks:createComputeTask(time, "chartplays", state, total)
	cmds.list()
end

function cmds.start_total_rating()
	local total = domain.users:getUsersCount() * leaderboards:getLeaderboardsCount()
	local task = compute_tasks:createComputeTask(os.time(), "total_rating", "new", total)
	cmds.list()
end

---Recomputes chartplays. Without arguments, or with "all", every chartplay; otherwise only
---those in the given compute state ("new", "valid" or "invalid").
---@param state string?
---@return integer failures
function cmds.chartplays(state)
	local ids = {}
	if not state or state == "all" then
		for _, chartplay in ipairs(charts_repo:getChartplays()) do
			table.insert(ids, chartplay.id)
		end
	else
		assert(state == "new" or state == "valid" or state == "invalid", "invalid compute state: " .. state)
		ids = snapshot_chartplay_ids(os.time(), state)
	end
	return recompute_chartplays(ids)
end

---Recomputes one chartplay and saves it.
---@param id string|integer
---@return integer failures
function cmds.chartplay(id)
	id = assert(tonumber(id))
	local chartplay = assert(charts_repo:getChartplay(id), "chartplay not found")
	local rating, rating_pp = chartplay.rating, chartplay.rating_pp
	local ret, err = charts_computer:computeChartplay(chartplay)
	if not ret then
		print(("chartplay %d failed: %s"):format(id, err))
		return 1
	end
	local saved = assert(charts_repo:getChartplay(id))
	print(("chartplay %d: rating %s -> %s, rating_pp %s -> %s"):format(
		id,
		tostring(rating),
		tostring(saved.rating),
		tostring(rating_pp),
		tostring(saved.rating_pp)
	))
	return 0
end

---Recomputes every chartdiff. A chartdiff with a chartplay recomputes that play with it.
---@return integer failures
function cmds.chartdiffs()
	local ids = {}
	for _, chartdiff in ipairs(charts_repo:getChartdiffs()) do
		table.insert(ids, chartdiff.id)
	end
	return recompute_chartdiffs(ids)
end

---Recomputes one chartdiff and saves it.
---@param id string|integer
---@return integer failures
function cmds.chartdiff(id)
	id = assert(tonumber(id))
	local chartdiff = assert(charts_repo:getChartdiff(id), "chartdiff not found")
	local enps_diff, rizu_diff = chartdiff.enps_diff, chartdiff.rizu_diff
	local ret, err = charts_computer:computeChartdiff(chartdiff)
	if not ret then
		print(("chartdiff %d failed: %s"):format(id, err))
		return 1
	end
	local saved = assert(charts_repo:getChartdiff(id))
	print(("chartdiff %d: enps_diff %s -> %s, rizu_diff %s -> %s"):format(
		id,
		tostring(enps_diff),
		tostring(saved.enps_diff),
		tostring(rizu_diff),
		tostring(saved.rizu_diff)
	))
	return 0
end

---Rebuilds every leaderboard's cached values (total rating, accuracy, play counts, ranks,
---history) from the current chartplays, and the affected users' submission aggregates
---(play counts, play time), whose chartdiff durations and valid-play set a recompute changes.
function cmds.leaderboards()
	---@type {[integer]: boolean}
	local affected = {}
	for _, lb in ipairs(leaderboards:getLeaderboards()) do
		for _, user_id in ipairs(leaderboard_candidate_user_ids(lb)) do
			affected[user_id] = true
		end
		update_leaderboard(lb)
	end
	for user_id in pairs(affected) do
		repos.users_repo:updateUserSubmissionAggregates(user_id)
	end
	print(("user aggregates rebuilt for %d users"):format(#table_util.keys(affected)))
end

function cmds.rolling_leaderboards()
	for _, lb in ipairs(leaderboards:getLeaderboards()) do
		if lb.window_days then
			update_leaderboard(lb)
		end
	end
end

---Rebuilds one leaderboard's cached values, see leaderboards.
---@param id string|integer
function cmds.leaderboard(id)
	id = assert(tonumber(id))
	local lb = assert(leaderboards:getLeaderboard(id), "leaderboard not found")
	---@type {[integer]: boolean}
	local affected = {}
	for _, user_id in ipairs(leaderboard_candidate_user_ids(lb)) do
		affected[user_id] = true
	end
	update_leaderboard(lb)
	for user_id in pairs(affected) do
		repos.users_repo:updateUserSubmissionAggregates(user_id)
	end
	print(("user aggregates rebuilt for %d users"):format(#table_util.keys(affected)))
end

function cmds.compute_jobs(state, limit)
	limit = limit and assert(tonumber(limit)) or 100
	for _, job in ipairs(domain.compute_jobs:getJobs(state, limit)) do
		print(stbl.encode(job))
	end
end

function cmds.requeue_compute_job(id)
	id = assert(tonumber(id))
	local job, err = domain.compute_jobs:requeue(id)
	assert(job, err)
	print(stbl.encode(job))
end

function cmds.chartplay_effects(state, limit)
	limit = limit and assert(tonumber(limit)) or 100
	for _, effect in ipairs(domain.chartplay_effects:getEffects(state, limit)) do
		print(stbl.encode(effect))
	end
end

function cmds.requeue_chartplay_effect(id)
	id = assert(tonumber(id))
	local effect, err = domain.chartplay_effects:requeue(id)
	assert(effect, err)
	print(stbl.encode(effect))
end

---Dry run: prints the stored chartplay/chartdiff next to a fresh computation, saves nothing.
function cmds.compute_chartplay(id)
	id = assert(tonumber(id))

	local _chartplay = assert(chartplays:getChartplay(id))
	local _chartdiff = charts_repo:getChartdiffByChartdiffKey(_chartplay)

	print("-- Saved chartplay")
	print(stbl.encode(_chartplay))

	print("-- Saved chartdiff")
	if _chartdiff then
		_chartdiff.notes_preview = "hidden"
		print(stbl.encode(_chartdiff))
	else
		print("missing")
	end

	local compute_data_loader = domain.compute_data_loader

	local chart_file_data = assert(compute_data_loader:requireChart(_chartplay.hash))
	local replay_and_data = assert(compute_data_loader:requireReplay(_chartplay.replay_hash))

	local ctx = ComputeContext()

	assert(ctx:fromFileData(
		chart_file_data.name,
		chart_file_data.data,
		_chartplay.index
	))

	local replay = replay_and_data.replay

	ctx:applyModifierReorder(replay)

	local chartdiff = ctx:computeBase(replay)
	chartdiff.notes_preview = "hidden"

	local chartplay_computed = assert(ctx:computeReplay(replay))

	print("-- Computed chartplay")
	print(stbl.encode(chartplay_computed))

	print("-- Computed chartdiff")
	print(stbl.encode(chartdiff))
end

function cmds.activity_graph()
	local users = domain.users:getUsers()

	for _, user in ipairs(users) do
		db.db:query("BEGIN")
		db.db:query("DELETE FROM user_activity_days WHERE user_id = ?", {user.id})

		---@type {submitted_at: integer}[]
		local plays = db.db:query("SELECT submitted_at FROM chartplays WHERE submitted_at > 0 AND user_id = ?", {user.id})

		---@type {[integer]: {[string]: integer}}
		local activity = {}

		for _, p in ipairs(plays) do
			local submitted_at = tonumber(p.submitted_at)
			for _, tz in ipairs(ActivityTimezones) do
				local tz_key = tz:encode()

				local adjusted_time = submitted_at + tz:seconds()
				local ymd = os.date("!%Y-%m-%d", adjusted_time)

				activity[tz_key] = activity[tz_key] or {}
				activity[tz_key][ymd] = (activity[tz_key][ymd] or 0) + 1
			end
		end

		for tz_key, t in pairs(activity) do
			for ymd, count in pairs(t) do
				local y, m, d = ymd:match("(%d+)-(%d+)-(%d+)")
				db.db:query([[
					INSERT INTO user_activity_days (user_id, timezone, year, month, day, count)
					VALUES (?, ?, ?, ?, ?, ?)
				]], {user.id, tz_key, tostring(y), tostring(m), tostring(d), count})
			end
		end

		db.db:query("COMMIT")

		print(user.id, #plays)
	end
end

function cmds.update_rank_history(id)
	id = assert(tonumber(id))
	local lb = assert(domain.leaderboards:getLeaderboard(id))

	db.db:query("BEGIN")
	domain.leaderboards:updateHistories(os.time(), lb)
	db.db:query("COMMIT")
end

function cmds.update_rank_history_all()
	local lbs = domain.leaderboards:getLeaderboards()
	for _, lb in ipairs(lbs) do
		print(lb.id)
		db.db:query("BEGIN")
		domain.leaderboards:updateHistories(os.time(), lb)
		db.db:query("COMMIT")
	end
end

function cmds.compute_rank_history(id)
	id = assert(tonumber(id))
	local lb = assert(domain.leaderboards:getLeaderboard(id))

	db.db:query("BEGIN")
	domain.leaderboards:computeHistories(os.time(), lb)
	db.db:query("COMMIT")
end

function cmds.ranks()
	repos.leaderboards_repo:updateLeaderboardUserRanks()
end

function cmds.chartplays_count()
	repos.users_repo:updateChartplaysCount()
end

function cmds.play_time()
	repos.users_repo:updatePlayTime()
end

function cmds.chartmetas_count()
	repos.users_repo:updateChartmetasCount()
end

function cmds.auth_codes()
	local codes = db.db:query([[
		SELECT
			auth_codes.code,
			auth_codes.type,
			users.id,
			users.name,
			users.email
		FROM auth_codes
		INNER JOIN users ON
			users.id = auth_codes.user_id
		WHERE
			auth_codes.used = 0 AND auth_codes.code NOT LIKE 'sha256:%'
		;
	]])

	for _, c in ipairs(codes) do
		print(c.code, tonumber(c.id), c.name, c.email)
	end
end

function cmds.import_difftable(path, tag)
	assert(path, "missing path")
	assert(tag, "missing tag")

	local difftable = repos.difftables_repo:getDifftableByTag(tag)
	if not difftable then
		print("missing difftable")
		return
	end

	---@type {[string]: {level: string}[]}
	local data = json.decode(io_util.read_file(path))

	for _, dt_cm in ipairs(repos.difftables_repo:getDifftableChartmetas(difftable.id)) do
		data[dt_cm.hash] = nil
	end

	print(("adding %d hashes"):format(#table_util.keys(data)))

	local DifftableChartmeta = require("sea.difftables.DifftableChartmeta")

	local time = os.time()

	---@type sea.DifftableChartmeta[]
	local dt_cms = {}
	for hash, charts in pairs(data) do
		for i, chart in ipairs(charts) do
			local dt_cm = DifftableChartmeta()
			dt_cm.user_id = 0
			dt_cm.difftable_id = difftable.id
			dt_cm.hash = hash
			dt_cm.index = i
			dt_cm.level = tonumber(chart.level) or 0
			dt_cm.is_deleted = false
			dt_cm.created_at = time
			dt_cm.updated_at = time
			table.insert(dt_cms, dt_cm)
		end
	end

	for _, t in ipairs(table_util.slices(dt_cms, 100)) do
		repos.difftables_repo:insertDifftableChartmetas(t)
	end
end

function cmds.check_chartplay(lb_id, cp_id)
	lb_id = assert(tonumber(lb_id))
	cp_id = assert(tonumber(cp_id))

	local leaderboards_repo = repos.leaderboards_repo

	local lb = assert(leaderboards_repo:getLeaderboard(lb_id))
	local cp = assert(charts_repo:getChartplay(cp_id))

	print(leaderboards_repo:checkChartplay(lb, cp))
end

function cmds.osu_api_check(hash)
	assert(hash)
	local beatmap = domain.osu_beatmaps:getOrCreateOsuBeatmapByHash(hash, os.time())
	print(stbl.encode(beatmap))
end

function cmds.delete(id)
	id = assert(tonumber(id))
	compute_tasks:deleteProcess(id)
	cmds.list()
end

function cmds.list()
	local cps = compute_tasks:getComputeTasks()
	print("Compute processes:")
	for _, cp in ipairs(cps) do
		print(stbl.encode(cp))
	end
end

local usage = [[
Usage: ./sea-cli <command> [args...]

Recompute:
  chartdiff <id>                  Recompute one chartdiff and save it
  chartdiffs                      Recompute every chartdiff
  chartplay <id>                  Recompute one chartplay (score) and save it
  chartplays [all|new|valid|invalid]
                                  Recompute chartplays (default: all). A chartplay recompute
                                  also rewrites its chartdiff.
  compute_chartplay <id>          Dry run: print stored vs freshly computed values, save nothing
  start_chartplays <state>        Create a compute task for chartplays in a state (legacy)
  start_total_rating              Create a compute task for leaderboard totals (legacy)
  run <task_id>                   Run a compute task created by start_*
  list                            List compute tasks
  delete <task_id>                Delete a compute task

Leaderboards:
  leaderboards                    Rebuild cached leaderboard values (total rating, accuracy,
                                  play counts, ranks, history) for every leaderboard, plus
                                  affected users' play counts and play time
  leaderboard <id>                Same for one leaderboard
  rolling_leaderboards            Refresh only rolling leaderboards
  ranks                           Recompute leaderboard ranks only

Compute jobs:
  compute_jobs [state] [limit]
  requeue_compute_job <id>
  chartplay_effects [state] [limit]
  requeue_chartplay_effect <id>

Maintenance:
  ranks, chartplays_count, play_time, chartmetas_count
  update_rank_history <leaderboard_id>, update_rank_history_all, compute_rank_history <id>
  activity_graph
  auth_codes
  import_difftable <path> <tag>
  check_chartplay <leaderboard_id> <chartplay_id>
  osu_api_check <hash>

The database defaults to server-state/server.db; set RIZU_SERVER_DB to use another file.
]]

local command = arg[1]
local f = cmds[command]
if command == "help" or command == "--help" or command == "-h" then
	print(usage)
elseif f then
	local ok, failures = xpcall(f, debug.traceback, unpack(arg, 2))
	db:close()
	if not ok then
		print(failures)
		os.exit(1)
	end
	if type(failures) == "number" and failures > 0 then
		os.exit(1)
	end
else
	print(usage)
	os.exit(1)
end
