local GameplayChart = require("rizu.gameplay.GameplayChart")
local Settings = require("rizu.config.Settings")
local ReplayBase = require("sea.replays.ReplayBase")
local ComputeContext = require("sea.compute.ComputeContext")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

local chartfile_name = "chart.sph"
local chartfile_data = [[
# metadata
title Title
artist Artist
name Name
creator Creator
audio audio.mp3
input 4key

# notes
1000 =0
0100
0010
0001
1000 =4
]]

---@param t testing.T
function test.all(t)
	local fs = FakeFilesystem()
	local settings = Settings.createConfig(fs)

	local dir = "chart_set"
	local chartview = {
		location_dir = dir,
		location_path = dir .. "/" .. chartfile_name,
		chartfile_name = chartfile_name,
		index = 1,
	}

	fs:createDirectory(dir)
	fs:write(chartview.location_path, chartfile_data)

	local gl = GameplayChart(settings, fs, chartview)

	gl:load(ReplayBase(), ComputeContext())
end

---@param t testing.T
function test.worker_decode_errors_are_returned_not_thrown(t)
	local data = [[osu file format v14
[General]
Mode:0
SampleSet:Invalid
[Difficulty]
CircleSize:4
OverallDifficulty:5
[TimingPoints]
0,500,4,1,0,100,1,0
[HitObjects]
100,100,1000,1,0,0:0:0:0:
]]
	-- Exercise the same dumped, upvalue-free entry point used by thread.async.
	---@type fun(...): {error: string}
	local compute = assert(loadstring(string.dump(GameplayChart.compute)))
	local config = {tempoFactor = "primary", primaryTempo = 120, autoKeySound = false, swapVelocityType = false}
	local view = {chartfile_name = "test.osu", index = 1}
	local result = compute(view, data, nil, ReplayBase(), config)
	t:assert(result.error:find("invalid general sample set", 1, true))
	local modes = require("rizu.gameplay.Gamemodes")
	local osu = modes.osu
	rawset(modes, "osu", nil)
	local valid = compute(view, data:gsub("SampleSet:Invalid", "SampleSet: None"), nil, ReplayBase(), config)
	modes.osu = osu
	t:eq(valid.error, "No gamemode installed for osu.")
	view.index = 999
	local invalid_index = compute(view, data:gsub("SampleSet:Invalid", "SampleSet: None"), nil, ReplayBase(), config)
	t:eq(type(invalid_index.error), "string")
end

---@param t testing.T
function test.packed_worker_result_restores_mania(t)
	local compute = assert(loadstring(string.dump(GameplayChart.computePacked)))
	local fs = FakeFilesystem()
	local loader = GameplayChart(Settings.createConfig(fs), fs, {chartfile_name = chartfile_name, index = 1})
	local base = ReplayBase()
	local data = {}
	base:exportReplayBase(data)
	---@type string?, string?
	local packed, err = compute(loader:getChartviewData(), chartfile_data, nil, data, loader:getConfig())
	assert(packed, err)
	local result = require("string.buffer").decode(packed)
	local ctx = ComputeContext()
	local checkpoints = 0
	loader:applyComputed(base, ctx, result, function()
		checkpoints = checkpoints + 1
	end)
	t:assert(checkpoints > 0)
	t:assert(ctx.diffcalc_context)
	t:tdeq(base.modifiers, result.mode_data.modifiers)
	t:eq(ctx.chartmeta.mode, "mania")
	t:eq(ctx.chartdiff.notes_count, 5)
	t:eq(#ctx.chart.notes:getLinkedNotes(), result.snapshot.notes.count)
end

---@param t testing.T
function test.plugin_mode_only_matches_standalone_files(t)
	local modes = require("rizu.gameplay.Gamemodes")
	---@type rizu.gameplay.Gamemode
	local plugin = modes.taiko + {}
	plugin.name = "custom"
	function plugin:matchesFile(filename, meta)
		return filename == "custom.osu" and meta.mode == "taiko"
	end
	local data = [[osu file format v14
[General]
Mode:1
[Difficulty]
CircleSize:4
OverallDifficulty:5
[TimingPoints]
0,500,4,1,0,100,1,0
[HitObjects]
100,100,1000,1,0,0:0:0:0:
]]
	local fs = FakeFilesystem()
	local loader = GameplayChart(Settings.createConfig(fs), fs, {
		chartfile_name = "custom.osu", location_path = "custom.osu", index = 1, standalone = true,
	})
	local view = loader:getChartviewData()
	modes.custom = plugin
	local disk = GameplayChart.compute(view, data, nil, ReplayBase(), loader:getConfig())
	view.standalone = false
	local library = GameplayChart.compute(view, data, nil, ReplayBase(), loader:getConfig())
	rawset(modes, "custom", nil)
	t:eq(disk.gameplay_mode, "custom")
	t:eq(disk.chartmeta.mode, "taiko")
	t:eq(library.gameplay_mode, "taiko")
end

return test
