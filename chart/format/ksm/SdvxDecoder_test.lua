local ModeNotes = require("chart.model.ModeNotes")
local ChartDecoder = require("chart.format.ksm.ChartDecoder")
local test = {}
local source = [[title=fixture
artist=test
effect=test
difficulty=light
level=5
t=120
m=music.ogg
o=125
po=1000
--
2000|20|0o
2000|00|::
0000|00|o0
0000|00|--
--
]]

---@param t testing.T
function test.native_geometry_and_audio(t)
	local chart = ChartDecoder():decode(source, ("a"):rep(32))[1].chart
	t:eq(#ModeNotes.read(chart, "sdvx").lasers, 2)
	t:eq(chart.layers.audio:getPointList()[1].absoluteTime, -0.125)
end

---@param t testing.T
function test.music_gain_can_exceed_one(t)
	local chart = ChartDecoder():decode((source:gsub("m=music.ogg", "m=music.ogg\nmvol=125")), ("a"):rep(32))[1].chart
	for _, note in chart.notes:iter() do
		if note.column == "audio" then t:eq(note.data.sounds[1][2], 1.25); return end
	end
	error("missing audio note")
end

return test
