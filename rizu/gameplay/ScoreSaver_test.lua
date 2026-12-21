local GameplayInteractor = require("rizu.gameplay.GameplayInteractor")
local Notifications = require("rizu.notifications.Notifications")
local ScoreSaver = require("rizu.gameplay.ScoreSaver")
local ScoreEngine = require("rizu.engine.ScoreEngine")
local LibraryTestContext = require("rizu.library.LibraryTestContext")
local FakeFilesystem = require("fs.FakeFilesystem")
local TestChartFactory = require("sea.chart.TestChartFactory")
local ReplayBase = require("sea.replays.ReplayBase")

local test = {}

---@param t testing.T
function test.failed_writes_leave_no_partial_score(t)
	local ctx = LibraryTestContext()
	local fs = FakeFilesystem()
	local data = {hash = ("a"):rep(32), notes_count = 1, judges_count = 1, rate = 1}
	local compute = {
		chartmeta = TestChartFactory():createChartmeta(data),
		chartdiff = TestChartFactory():createChartdiff(data),
	}
	local config = {chartplay_id = 42}
	local saver = ScoreSaver(fs, ctx.lib, {configs = {select = config}}, {connected = false}, compute)
	local base = ReplayBase()
	local engine = ScoreEngine()
	engine:load(compute.chartdiff)
	engine:createByTimings(base.timings, nil, true)
	engine:receive({index = 1, column = 1, type = "tap", time = 1, delta_time = 0, old_state = "clear", new_state = "passed"})
	local session = {
		rhythm_engine = {time_engine = {playback_rate_valid = true}, score_engine = engine, pause_counter = {count = 0}},
		replay_recorder = {getFrames = function() return {} end},
	}
	function fs:write() return false, "disk full" end
	local notifications = Notifications()
	GameplayInteractor.saveScore({
		game = {notifications = notifications},
		score_saver = saver,
		gameplay_session = session,
	}, base)
	local notice = notifications.notifications[1]
	t:eq(notice.kind, "error")
	t:eq(notice.text, "Replay write failed: disk full")
	t:eq(#ctx.lib.chartsRepo:getChartplays(), 0)

	fs.write = FakeFilesystem.write
	fs:createDirectory("userdata/replays")
	local db = ctx.lib.database.db
	db:query("CREATE TRIGGER fail_hits BEFORE INSERT ON chartplay_hits BEGIN SELECT RAISE(ABORT, 'hits failed'); END")
	t:assert(assert(saver:saveScore(session, base)):find("hits failed"))
	t:eq(#ctx.lib.chartsRepo:getChartdiffs(), 0)
	t:eq(#ctx.lib.chartsRepo:getChartplays(), 0)
	t:eq(compute.chartplay, nil)
	t:eq(config.chartplay_id, 42)

	db:exec("DROP TRIGGER fail_hits")
	session.rhythm_engine.time_engine.playback_rate_valid = false
	saver.seaClient.connected = true
	t:eq(saver:saveScore(session, base), nil)
	local log = assert(fs:read(saver.submission_log.path))
	t:assert(log:find("reason=playback_rate_discrepancy"))
	t:assert(not log:find("started"))
	t:eq(#ctx.lib.chartsRepo:getChartplays(), 1)
	t:eq(config.chartplay_id, compute.chartplay.id)
	ctx:cleanup()
end

return test
