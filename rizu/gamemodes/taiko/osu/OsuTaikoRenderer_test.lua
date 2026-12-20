local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local OsuTaikoRenderer = require("rizu.gamemodes.taiko.osu.OsuTaikoRenderer")
local test = {}

---@param t testing.T
function test.uses_height_scaled_640_by_480_taiko_reference_field(t)
	local renderer = OsuTaikoRenderer({fs = {}})
	local scale, field_width = renderer:getField(1920, 1080)
	t:eq(scale, 2.25)
	t:eq(field_width, 1920 / 2.25)

	scale, field_width = renderer:getField(640, 480)
	t:eq(scale, 1)
	t:eq(field_width, 640)

	local x, y = renderer:getNotePosition(10, 10, field_width, 1.5)
	t:eq(x, 160)
	t:eq(y, 197)
	x, y = renderer:getNotePosition(11.5, 10, field_width, 1.5)
	t:eq(x, 760)
	t:eq(y, 197)
end

---@param t testing.T
function test.uses_stable_taiko_gamefield_sprite_ratio(t)
	local renderer = OsuTaikoRenderer({fs = {}})
	-- HitObjectManagerTaiko derives its 128px texture scale from the 512px
	-- gamefield's forced CS=-3 sprite diameter.
	local sprite_ratio = (512 / 8 * (1 - 0.7 * -3 / 5)) / 128
	t:aeq(renderer:getGamefieldSpriteScale(), sprite_ratio, 1e-9)
	t:aeq(113 * renderer:getNoteSpriteScale(true), 80.23, 1e-9)
	t:aeq(113 * renderer:getNoteSpriteScale(false), 52.1495, 1e-9)
	t:aeq(200 * renderer:getWindowSpriteScale(), 125, 1e-9)
	t:aeq(renderer:getStretchedSpriteScale(640, 1024), 0.625, 1e-9)
end

---@param t testing.T
function test.timing_points_set_each_notes_approach_after_worker_restore(t)
	local GameplayChart = require("rizu.gameplay.GameplayChart")
	local SnapshotRestorer = require("chart.refchart.SnapshotRestorer")
	local Rules = require("rizu.gamemodes.taiko.Rules")
	local data = [[osu file format v14
[General]
Mode:1
[Difficulty]
CircleSize:5
OverallDifficulty:5
[TimingPoints]
0,500,4,1,0,100,1,0
2000,250,4,1,0,100,1,0
2000,-50,4,1,0,100,0,0
2500,1000,4,1,0,100,1,0
[HitObjects]
256,192,1000,1,0,0:0:0:0:
256,192,2000,1,0,0:0:0:0:
256,192,2500,1,0,0:0:0:0:
]]
	local result = GameplayChart.compute({chartfile_name = "native.osu", location_path = "native.osu", index = 1}, data, nil, {rate = 1},
		{tempoFactor = "average", primaryTempo = 180, autoKeySound = false, swapVelocityType = false})
	assert(not result.error, result.error)
	local rules = Rules(assert(SnapshotRestorer():restore(result.snapshot)))
	local states = rules.states
	t:eq(states[1].preempt, 1.5)
	t:eq(states[2].preempt, 0.375)
	t:eq(states[3].preempt, 3)
	t:eq(states[2].visible_from, -0.5)
	local renderer = OsuTaikoRenderer({fs = {}})
	t:eq(renderer:getNotePosition(2, 1.5, 640, states[2].preempt), 960)
	t:eq(renderer:getNotePosition(2.5, 1.5, 640, states[3].preempt), 360)
end

---@param t testing.T
function test.rolls_score_and_accuracy_and_resets_on_retry(t)
	local rules = {score = 1000, accuracy = 0.98765}
	local engine = {rules = rules}
	local api = FakeGameApi()
	local hp = 0.8
	api.gameplay.getHealths = function() return hp end
	local renderer = OsuTaikoRenderer({fs = {}, api = api, rhythm_engine = engine})
	renderer:updateHud(1 / 60)
	t:eq(renderer.hp_bar.display, 0.2)
	t:eq(renderer.score_state.value, 250)
	t:eq(renderer.accuracy_state.value, 49.385)
	renderer:updateHud(1)
	t:aeq(renderer.score_state.value, 1000, 0.001)
	t:aeq(renderer.accuracy_state.value, 98.77, 0.001)
	hp = 0
	engine.rules = {score = 0, accuracy = 0}
	renderer:updateHud(1 / 60)
	t:eq(renderer.hp_bar.display, 0)
	t:eq(renderer.score_state.value, 0)
	t:eq(renderer.accuracy_state.value, 0)
end

return test
