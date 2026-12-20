local OsuAimRenderer = require("rizu.gamemodes.osu.osu.OsuAimRenderer")
local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local test = {}

---@param t testing.T
function test.loads_the_given_osu_skin_and_uses_sprite_renderers(t)
	local loaded = {}
	local skin = {path = "skins/two", files = {}}
	local game = {
		fs = {},
		rhythm_engine = {rules = {objects = {}}, visual_info = {time = 0}},
	}
	local renderer = OsuAimRenderer(game, skin)
	local renderer_fields = renderer
	renderer_fields.slider_graphics.prepare = function() end
	renderer_fields.slider_graphics.load = function() end
	renderer_fields.skin_graphics.setFallbackArchive = function() end
	renderer_fields.skin_graphics.load = function(graphics, assets)
		loaded.path = graphics.skin.path
		loaded.assets = assets
		graphics.loaded = true
	end

	renderer:load()
	t:eq(loaded.path, "skins/two")
	t:eq(loaded.assets[1].group, "playfield")
	t:eq(renderer.sprites.hitcircle, nil)
	t:eq(renderer.skin_graphics.skin, skin)
end

---@param t testing.T
function test.animates_hud_and_places_combo_with_a_40px_font(t)
	local api = FakeGameApi()
	api.gameplay.getProgress = function() return 0.25 end
	local engine = {rules = {score = 1000, accuracy = 0.98, combo = 3, combo_time = 0}}
	local renderer = OsuAimRenderer({fs = {}, api = api, rhythm_engine = engine})
	renderer:updateHud(1 / 60)
	t:eq(renderer.score_state.value, 250)
	t:eq(renderer.accuracy_state.value, 49)
	t:eq(renderer.progress.progress, 0.25)

	local draws = {} ---@type table[]
	local font = {
		getImage = function() return true end,
		measure = function() return 42, 40 end,
		draw = function(_, text, scale, y)
			draws[#draws + 1] = {text, scale, y}
			return 40 * scale
		end,
	}
	local pie = renderer.progress
	local cx, cy = 0, 0
	function pie:draw()
		cx, cy = love.graphics.transformPoint(self.width / 2, self.height / 2)
	end
	love.graphics.push("all")
	love.graphics.origin()
	renderer:drawScore(engine.rules, 634, 0, font)
	love.graphics.pop()
	t:aeq(cx, 634 - 42 * 0.36 - 24, 1e-4)
	t:aeq(cy, 27 + 40 * 0.18, 1e-4)
	renderer:drawCombo(engine.rules, 1, 2, 472, font)
	t:eq(draws[1][1], "00000250")
	t:eq(draws[2][1], "49.00%")
	t:eq(draws[3][1], "3x")
	t:eq(draws[3][2], 0.8)
	t:aeq(draws[3][3], 444.8, 1e-6)
	engine.rules = {score = 0, accuracy = 1}
	renderer:updateHud(1 / 60)
	t:eq(renderer.score_state.value, 0)
	t:eq(renderer.accuracy_state.value, 50)
end

---@param t testing.T
function test.health_follows_damage_and_recovery_and_resets_on_retry(t)
	local api = FakeGameApi()
	local hp = 0.4
	api.gameplay.getHealths = function() return hp end
	local engine = {rules = {score = 0, accuracy = 1}}
	local renderer = OsuAimRenderer({fs = {}, api = api, rhythm_engine = engine})
	renderer:updateHud(1 / 60)
	t:aeq(renderer.hp_bar.display, 0.9, 1e-6)
	hp = 1
	renderer:updateHud(1 / 60)
	t:aeq(renderer.hp_bar.display, 0.925, 1e-6)
	engine.rules = {score = 0, accuracy = 1}
	renderer:updateHud(1 / 60)
	t:eq(renderer.hp_bar.display, 1)
end

return test
