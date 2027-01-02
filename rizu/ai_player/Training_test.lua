local LibraryTestContext = require("rizu.library.LibraryTestContext")
local FakeFilesystem = require("fs.FakeFilesystem")
local Factory = require("sea.chart.TestChartFactory")
local Hits = require("rizu.library.repos.ChartplayHitsRepo")
local SphPreview = require("chart.format.sph.SphPreview")
local Model = require("rizu.ai_player.Model")

local test = {}

---@param t testing.T
function test.train_cache_refit(t)
	local ctx = LibraryTestContext()
	local lib = ctx.lib
	local db = lib.worker.db
	local fs = FakeFilesystem()
	db.fs = fs
	-- Exercise a cached specification so the coverage runner avoids the full tuning grid.
	lib.player_models["4key"] = {loss = "log", ridge = .02, days = 180, version = 2, models = {}, count = 60}
	local factory, hits = Factory(), Hits(db.models)
	local events, lines = {}, {} ---@type rizu.LogicNoteChange[], table[]
	for i = 1, 80 do
		local key = 1 + i % 4
		lines[i] = {offset = i * .1, notes = {[key] = true}}
		events[i] = {index = i, column = "key" .. key, type = "tap", time = i * .1,
			delta_time = 0, old_state = "clear", new_state = "passed"}
	end
	local preview = SphPreview:encode(lines)
	---@param i integer
	---@param mode string
	local function add(i, mode)
		local offset = mode == "4key" and 0 or 100
		local data = {id = offset + i, inputmode = mode, hash = ("%032x"):format(offset + i % 10),
			rate = 1, notes_count = #lines,
			judges_count = #lines, notes_preview = preview, created_at = i * 86400}
		if i <= 10 then db.models.chartdiffs:create(factory:createChartdiff(data)) end
		db.models.chartplays:create(factory:createChartplay(data))
		hits:setHits(data.id, {notes_count = #lines, inputmode = mode}, events)
	end
	for i = 1, 60 do add(i, "4key") end
	local training = {} ---@type boolean[]
	lib.onPlayerTrainingChanged:add(function() table.insert(training, lib.training_player == true) end)
	lib:trainPlayer("4key")
	lib:trainPlayer()
	t:eq(#lib.tasks, 1)
	ctx:process()
	t:tdeq(training, {true, false})
	local initial = assert(Model.decode(fs:read(Model.path("4key"))))
	t:eq(initial.count, 60)
	t:assert(require("rizu.ai_player.Judgements").v2(Model.predictNotes(initial, Model.notes(preview, 1, "4key"), "4key"), 8.5) > .9999)
	add(61, "4key")
	for i = 1, #lines do
		lines[i] = {offset = i * .1, notes = {[8] = true}}
		events[i].column = "scratch1"
	end
	preview = SphPreview:encode(lines)
	for i = 1, 60 do add(i, "7key1scratch") end
	local four = lib.player_models["4key"]
	lib.player_models["7key1scratch"] = initial
	lib:trainPlayer("7key1scratch")
	ctx:process()
	t:eq(lib.player_models["4key"], four)
	local scratch = assert(lib.player_models["7key1scratch"])
	t:eq(assert(Model.decode(fs:read(Model.path("7key1scratch")))).count, 60)
	local reads = 0 ---@type integer
	local find = db.models.chartplay_hits.find
	function db.models.chartplay_hits:find(...)
		reads = reads + 1
		return find(self, ...)
	end
	lib:trainPlayer("4key")
	ctx:process()
	t:eq(reads, 1)
	t:eq(lib.player_models["7key1scratch"], scratch)
	t:eq(assert(lib.player_models["4key"]).count, 61)
	t:eq(lib.status.stage, "idle")
	t:eq(lib.training_player, false)
	db.models.chartplays:delete({hash = ("%032x"):format(0)})
	db.models.chartplays:delete({hash = ("%032x"):format(100)})
	lib:trainPlayer()
	ctx:process()
	t:eq(lib.training_player, false)
	t:eq(assert(Model.decode(fs:read(Model.path("4key")))).count, 61)
	t:tdeq(training, {true, false, true, false, true, false, true, false})
	ctx:cleanup()
end

return test
