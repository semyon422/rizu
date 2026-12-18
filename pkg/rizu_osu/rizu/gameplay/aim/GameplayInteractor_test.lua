local ReplayBase = require("sea.replays.ReplayBase")
local GameplayInteractor = require("rizu.gameplay.GameplayInteractor")
local Aim = require("rizu.gameplay.aim.Gamemode")
local Gamemodes = require("rizu.gameplay.Gamemodes")
local ReplayStore = require("rizu.gameplay.ReplayStore")
local ReplayRecorder = require("rizu.engine.replay.ReplayRecorder")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

---@param t testing.T
function test.local_replay_base_replaces_the_selection_without_touching_it(t)
	local source = ReplayBase()
	source.rate = 2
	source.modifiers = {{id = 1, version = 1}}
	local fs = FakeFilesystem()
	local hash = ("a"):rep(32)
	local interactor = setmetatable({replay_base = source,
		replay_stores = {osu = ReplayStore(fs, Aim.ReplayBase)}}, {__index = GameplayInteractor})
	t:eq(interactor:getPreparationBase(), source)
	-- Mania modifiers do not reach another gamemode: only the rate is shared.
	local selected = Aim:getReplayBase(source)
	t:eq(selected.rate, 2)
	t:eq(selected.modifiers, nil)
	t:eq(Gamemodes.mania:getReplayBase(source), source)

	local recorder = ReplayRecorder()
	recorder:record(0, VirtualInputEvent(1, true, 1, {1, 2}))
	interactor.replay_stores.osu:save({play_type = "manual", replay_recorder = recorder, rhythm_engine = {
		chartmeta = {hash = hash, index = 1}, time_engine = {timer = {rate = 1.5}}}})
	t:eq(interactor:loadLocalReplay(hash, 1, "mania"), false)
	t:eq(interactor:loadLocalReplay(hash, 1, "osu"), true)
	local base = interactor:getPreparationBase()
	t:eq(base.rate, 1.5)
	t:eq(Aim:getReplayBase(base), base)
	t:eq(source.rate, 2)
	-- The worker thread receives plain data and rebuilds the same base from it.
	local data = {}
	base:exportReplayBase(data)
	data.format = "rizu-aim-sliders-1"
	local rebuilt = Aim:createReplayBase(data) --[[@as rizu.gameplay.aim.ReplayBase]]
	t:eq(rebuilt.rate, 1.5)
	t:eq(rebuilt:hasStacking(), false)
end

return test
