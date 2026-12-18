local Gameplay = require("rizu.gameplay.Gameplay")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")
local GlobalTimer = require("rizu.game.GlobalTimer")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Taiko = require("rizu_taiko.Gamemode")

local test = {}

---@param t testing.T
function test.play_and_retry_without_game_controller(t)
	local clock = GlobalTimer()
	---@type rizu.gameplay.Gameplay.Host
	local host = {settings = Settings.createConfig(FakeFilesystem()), global_timer = clock}
	local play = Gameplay(host)
	local chart = TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don", big = false, target = 1, sounds = {}},
	}}, "taiko")
	local meta = require("sea.chart.Chartmeta")()
	meta.mode, meta.format = "taiko", "osu"
	play:load(Taiko, {chart = chart, chartmeta = meta}, {
		audio_disabled = true, bindings = {a = 1},
	})
	play:play()
	local engine = assert(host.rhythm_engine) --[[@as rizu_taiko.Engine]]
	engine:setTime(1)
	play:receive({name = "keypressed", "f"})
	t:eq(engine.rules.hits, 0)
	play:receive({name = "keypressed", "a"})
	t:eq(engine.rules.hits, 1)
	play:pause()
	play:retry()
	t:ne(host.rhythm_engine, engine)
	local retry = assert(host.rhythm_engine) --[[@as rizu_taiko.Engine]]
	t:eq(retry.rules.hits, 0)
	play:update(0)
	play:unload()
	t:eq(host.rhythm_engine, nil)
end

return test
