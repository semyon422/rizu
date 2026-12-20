local Gameplay = require("rizu.gameplay.Gameplay")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")
local GlobalTimer = require("rizu.game.GlobalTimer")
local SkinRegistry = require("rizu.skin.SkinRegistry")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Taiko = require("rizu.gamemodes.taiko.Gamemode")

local test = {}

---@param t testing.T
function test.draw_standalone_playfield(t)
	if not love.graphics.isActive() then assert(love.window.setMode(640, 480)) end
	local fs = FakeFilesystem()
	local settings = Settings.createConfig(fs)
	local field = require("rizu.gameplay.Playfield")({
		fs = fs, settings = settings,
		skinRegistry = SkinRegistry(fs, settings),
	} --[[@as any]])
	local play = Gameplay(settings, GlobalTimer(), field)
	local chart = TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don", big = false, target = 1, sounds = {}},
	}}, "taiko")
	local meta = require("sea.chart.Chartmeta")()
	meta.mode, meta.format = "taiko", "osu"
	play:load(Taiko, {chart = chart, chartmeta = meta}, {audio_disabled = true})
	play:play()
	play:update(0)
	t:assert(assert(play:getPlayfield()):getPlayfield())
	play:draw(640, 480, love.math.newTransform())
	play:unload()
	t:eq(play:getPlayfield(), nil)
end

return test
