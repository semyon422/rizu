local FakeFilesystem = require("fs.FakeFilesystem")
local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local OsuFruitsRenderer = require("rizu.gamemodes.catch.osu.OsuFruitsRenderer")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Rules = require("rizu.gamemodes.catch.Rules")

local test = {}

---@param t testing.T
function test.draws_fallback_hud_and_resets_on_retry(t)
	if not love.graphics.isActive() then assert(love.window.setMode(640, 480)) end
	local chart = TestChart.create({circle_size = 5, approach_rate = 5, objects = {
		{time = 1, x = 256, kind = "fruit"},
		{time = 2, x = 0, kind = "droplet"},
	}}, "catch")
	local engine = {rules = Rules(chart), visual_info = {time = 1.1}}
	local api = FakeGameApi()
	api.gameplay.getProgress = function() return 0.1 end
	api.gameplay.getHealths = function() return engine.rules.health.hp / 200 end
	local renderer = OsuFruitsRenderer({fs = FakeFilesystem(), api = api, rhythm_engine = engine})
	engine.rules:update(1.1)
	renderer:draw(1280, 720, love.math.newTransform())
	renderer:updateHud(1 / 60)
	renderer:drawHud(1280, 720, love.math.newTransform())
	t:eq(renderer.score_state.value, 75)
	t:eq(renderer.accuracy_state.value, 50)
	t:eq(renderer.combo_font.glyph_count, 2)
	t:assert(renderer.hp_bar.quad)
	t:assert(renderer.hp_bar.display < 1)
	t:eq(renderer.progress.progress, 0.1)
	engine.rules = Rules(chart)
	renderer:updateHud(1 / 60)
	t:eq(renderer.score_state.value, 0)
	t:eq(renderer.hp_bar.display, 1)
	renderer:unload()
end

return test
