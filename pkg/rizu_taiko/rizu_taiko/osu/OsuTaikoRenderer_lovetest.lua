local FakeFilesystem = require("fs.FakeFilesystem")
local OsuTaikoRenderer = require("rizu_taiko.osu.OsuTaikoRenderer")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Rules = require("rizu_taiko.Rules")
local test = {}

---@param t testing.T
function test.draws_score_accuracy_and_combo_with_bundled_font(t)
	if not love.graphics.isActive() then assert(love.window.setMode(640, 480)) end
	local rules = Rules(TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don"},
	}}, "taiko"))
	for _, frame in ipairs(Rules.autoplay(rules.chart)) do rules:receive(frame.event, frame.time) end
	local renderer = OsuTaikoRenderer({
		fs = FakeFilesystem(), rhythm_engine = {rules = rules, visual_info = {time = 1.1}},
	})
	renderer:draw(1280, 720, love.math.newTransform())
	renderer:drawHud(1280, 720, love.math.newTransform())
	t:eq(renderer.score_font.glyph_count, 3)
	t:eq(renderer.combo_font.glyph_count, 1)
	renderer.game.rhythm_engine.visual_info.time = 2
	renderer:drawHud(640, 480, love.math.newTransform())
	t:eq(renderer.score_font.glyph_count, 7)
	renderer:unload()
end

return test
