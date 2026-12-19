local ModeNotes = require("chart.model.ModeNotes")
local ChartDecoder = require("chart.format.osu.ChartDecoder")
local RefChart = require("chart.refchart.RefChart")
local Restorer = require("chart.refchart.Restorer")
local test = {}

local data = [[osu file format v14
[General]
Mode:2
[Difficulty]
CircleSize:5
HPDrainRate:6
OverallDifficulty:5
SliderMultiplier:1
SliderTickRate:1
[Events]
2,1200,1800
[TimingPoints]
0,500,4,1,0,100,1,0
[HitObjects]
100,100,1000,1,0,0:0:0:0:
100,100,2000,6,0,L|300:100,2,200
256,192,5000,8,0,6000,0:0:0:0:
]]

---@param t testing.T
function test.native_objects_and_deterministic_showers_survive_snapshot(t)
	local chart = ChartDecoder():decode(data)[1].chart
	t:eq(#ModeNotes.read(chart, "osu").objects, 0)
	t:eq(tostring(chart.inputMode), "1fruits")
	t:eq(chart.data.hp_drain_rate, 6)
	t:eq(chart.data.peppy_stars, 3)
	t:tdeq(chart.data.breaks, {{start = 1.2, finish = 1.8}})
	t:eq(ModeNotes.read(chart, "catch").objects[2].new_combo, true)
	t:tdeq(ModeNotes.read(chart, "catch"), ModeNotes.read(ChartDecoder():decode(data)[1].chart, "catch"))
	local counts = {fruit = 0, droplet = 0, tiny = 0, banana = 0}
	local time = -math.huge
	local objects = ModeNotes.read(chart, "catch").objects ---@type chart.osu.CatchObject[]
	for _, object in ipairs(objects) do
		counts[object.kind] = counts[object.kind] + 1
		t:assert(object.time >= time)
		t:assert(object.x >= 0 and object.x <= 512)
		time = object.time
	end
	t:eq(counts.fruit, 4)
	t:eq(counts.droplet, 2)
	t:eq(counts.tiny, 28)
	t:eq(counts.banana, 17)
	t:tdeq(ModeNotes.read(Restorer():restore(RefChart(chart)), "catch"), ModeNotes.read(chart, "catch"))
end

return test
