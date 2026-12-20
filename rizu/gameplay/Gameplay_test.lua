local Gameplay = require("rizu.gameplay.Gameplay")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")
local GlobalTimer = require("rizu.game.GlobalTimer")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Taiko = require("rizu.gamemodes.taiko.Gamemode")

local test = {}

---@param t testing.T
function test.play_and_retry_without_game_controller(t)
	local clock = GlobalTimer()
	local play = Gameplay(Settings.createConfig(FakeFilesystem()), clock)
	local chart = TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don", big = false, target = 1, sounds = {}},
	}}, "taiko")
	local meta = require("sea.chart.Chartmeta")()
	meta.mode, meta.format = "taiko", "osu"
	play:load(Taiko, {chart = chart, chartmeta = meta}, {
		audio_disabled = true, bindings = {a = 1},
	})
	play:play()
	local engine = assert(play.rhythm_engine) --[[@as rizu.gamemodes.taiko.Engine]]
	engine:setTime(1)
	play:receive({name = "keypressed", "f"})
	t:eq(engine.rules.hits, 0)
	play:receive({name = "keypressed", "a"})
	t:eq(engine.rules.hits, 1)
	play:finish()
	local result = assert(play.result)
	t:eq(result.mode, "taiko")
	t:eq(result.hits, 1)
	play:retry()
	t:eq(play.result, nil)
	t:eq(result.hits, 1)
	t:ne(play.rhythm_engine, engine)
	local retry = assert(play.rhythm_engine) --[[@as rizu.gamemodes.taiko.Engine]]
	t:eq(retry.rules.hits, 0)
	play:update(0)
	play:unload()
	t:eq(play.rhythm_engine, nil)
end

return test
