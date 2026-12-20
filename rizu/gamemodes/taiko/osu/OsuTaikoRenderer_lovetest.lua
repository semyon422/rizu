local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local FakeFilesystem = require("fs.FakeFilesystem")
local OsuTaikoRenderer = require("rizu.gamemodes.taiko.osu.OsuTaikoRenderer")
local TestChart = require("rizu.gameplay.modes.TestChart")
local Rules = require("rizu.gamemodes.taiko.Rules")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local test = {}

---@param t testing.T
function test.draws_hud_and_loads_mascot_with_bundled_assets(t)
	if not love.graphics.isActive() then assert(love.window.setMode(640, 480)) end
	local rules = Rules(TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don"},
	}}, "taiko"))
	for _, frame in ipairs(Rules.autoplay(rules.chart)) do rules:receive(frame.event, frame.time) end
	local api = FakeGameApi()
	api.gameplay.getHealths = function() return rules.health end
	local renderer = OsuTaikoRenderer({
		api = api, fs = FakeFilesystem(), rhythm_engine = {rules = rules, visual_info = {time = 1.1}},
	})
	renderer:draw(1280, 720, love.math.newTransform())
	renderer:updateHud(1)
	renderer:drawHud(1280, 720, love.math.newTransform())
	t:eq(#renderer.mascot_idle, 2)
	t:eq(#renderer.mascot_kiai, 2)
	t:eq(renderer.score_font.glyph_count, 3)
	t:eq(renderer.combo_font.glyph_count, 1)
	t:eq(renderer.hp_bar.display, 1)
	t:assert(renderer.hp_bar.quad)
	renderer.game.rhythm_engine.visual_info.time = 2
	renderer:drawHud(640, 480, love.math.newTransform())
	t:eq(renderer.score_font.glyph_count, 7)
	renderer:unload()
end

---@param t testing.T
function test.draws_held_drum_sides_animated_skin_assets_and_note_flight(t)
	if not love.graphics.isActive() then assert(love.window.setMode(640, 480)) end
	local fs = FakeFilesystem()
	fs:createDirectory("skin")
	local files = {} ---@type string[]
	---@param name string
	---@param width integer
	---@param height integer
	---@param pixel fun(x: integer, y: integer): number, number, number, number
	local function sprite(name, width, height, pixel)
		local data = love.image.newImageData(width, height)
		data:mapPixel(pixel)
		local png = data:encode("png")
		fs:write("skin/" .. name, png:getString())
		files[#files + 1] = name
		png:release()
		data:release()
	end
	sprite("taiko-drum-inner.png", 32, 32, function() return 0, 1, 0, 1 end)
	sprite("taiko-drum-outer.png", 32, 32, function() return 0, 0, 1, 1 end)
	sprite("PippidonIdle0@2x.png", 48, 48, function() return 1, 0, 0, 1 end)
	sprite("pippidonidle1.png", 24, 24, function() return 0, 1, 0, 1 end)
	sprite("taiko-slider.png", 32, 135, function(x) return x < 16 and 1 or 0, 0, x < 16 and 0 or 1, 1 end)

	local rules = Rules(TestChart.create({overall_difficulty = 5, objects = {
		{time = 1, end_time = 1, kind = "note", color = "don", big = true},
	}}, "taiko"))
	local engine = {rules = rules, visual_info = {time = 0}}
	local renderer = OsuTaikoRenderer({fs = fs, rhythm_engine = engine}, {
		path = "skin", name = "Test", format = "osu", files = files, skin_ini = {General = {Version = "2.1"}},
	})
	local canvas = love.graphics.newCanvas(640, 480, {dpiscale = 1})
	local transform = love.math.newTransform()
	local function draw(time)
		engine.visual_info.time = time
		love.graphics.setCanvas(canvas)
		renderer:draw(640, 480, transform)
		love.graphics.setCanvas()
		return love.graphics.readbackTexture(canvas)
	end

	local idle = draw(0)
	local lane = {idle:getPixel(100, 145)}
	t:tdeq({idle:getPixel(5, 145)}, lane)
	t:tdeq({idle:getPixel(60, 145)}, lane)
	t:tdeq({idle:getPixel(2, 155)}, {1, 0, 0, 1})
	t:tdeq({idle:getPixel(120, 80)}, {0, 0, 1, 1})
	idle:release()

	rules:receive(VirtualInputEvent(1, true, 1), 0.5)
	rules:receive(VirtualInputEvent(4, true, 1), 0.5)
	local held = draw(0.5)
	t:tdeq({held:getPixel(5, 145)}, {0, 1, 0, 1})
	t:tdeq({held:getPixel(60, 145)}, {0, 0, 1, 1})
	t:tdeq({held:getPixel(2, 155)}, {0, 1, 0, 1})
	t:tdeq({held:getPixel(120, 80)}, {1, 0, 0, 1})
	held:release()

	rules:receive(VirtualInputEvent(1, false, 1), 0.6)
	rules:receive(VirtualInputEvent(4, false, 1), 0.6)
	rules:receive(VirtualInputEvent(2, true, 1), 1)
	rules:receive(VirtualInputEvent(2, false, 1), 1)
	local flying = draw(1.12)
	t:tdeq({flying:getPixel(5, 145)}, lane)
	t:tdeq({flying:getPixel(60, 145)}, lane)
	local r, g, b = flying:getPixel(110, 125)
	t:aeq(r, 235 / 255, 0.01)
	t:aeq(g, 69 / 255, 0.01)
	t:aeq(b, 44 / 255, 0.01)
	flying:release()
	rules:update(1.6)
	local faded = draw(1.6)
	local _, green = faded:getPixel(110, 125)
	t:eq(green, 0)
	faded:release()
	canvas:release()
	renderer:unload()
end

return test
