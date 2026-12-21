local ChartFactory = require("chart.format.notechart.ChartFactory")
local ChartfileReader = require("rizu.library.ChartfileReader")
local FakeFilesystem = require("fs.FakeFilesystem")
local Fixtures = require("chart.format.iidx.TestFixtures")
local digest = require("digest")

local test = {}

---@param chart chart.Chart
---@param sample_id string
---@return chart.Note?
local function find_sound_note(chart, sample_id)
	for _, note in chart.notes:iter() do
		local sounds = note.data.sounds
		if sounds and sounds[1] and sounds[1][1] == sample_id then
			return note
		end
	end
end

---@param chart chart.Chart
---@return notechart.Note?
local function find_bga_note(chart)
	for _, note in chart.notes:iter() do
		if note.type == "sprite" then
			return note
		end
	end
end

---@param t testing.T
function test.decode_chart_extracted_from_ifs_fixture(t)
	local chart_data = Fixtures.sampleChart()
	local fs = FakeFilesystem()
	fs:createDirectory("data")
	fs:createDirectory("data/sound")
	fs:write("data/sound/01234.ifs", Fixtures.ifs(1234, chart_data))
	local extracted_data = assert(ChartfileReader.read(fs, "data/sound/01234.ifs/01234/01234.1"))
	local song = {
		song_id = 1234,
		title = "Fixture Song",
		artist = "Fixture Artist",
		genre = "Fixture Genre",
		levels = {
			SPN = 3,
			SPH = 5,
			DPN = 4,
			DPH = 6,
		},
	}

	local charts = assert(ChartFactory:getCharts("01234/01234.1", extracted_data, nil, {
		song_id = 1234,
		iidx_song = song,
	}))

	t:eq(#charts, 2)
	t:eq(charts[1].chartmeta.hash, digest.hash("md5", chart_data, true))
	t:eq(charts[1].chartmeta.name, "SPN")
	t:eq(charts[1].chartmeta.title, "Fixture Song")
	t:eq(charts[1].chartmeta.artist, "Fixture Artist")
	t:eq(charts[1].chartmeta.source, "Fixture Genre")
	t:eq(charts[1].chartmeta.level, 3)
	t:eq(charts[1].chartmeta.inputmode, "7key1scratch")
	t:tdeq(charts[1].chart.resources.s3p["01234/01234.s3p"], {"01234/01234.s3p", "01234.s3p"})
	t:eq(charts[1].chart.resources["2dx"], nil)
	t:eq(assert(find_sound_note(charts[1].chart, "1")).type, "tap")
	t:eq(assert(find_sound_note(charts[1].chart, "3")).type, "sample")
	t:eq(charts[2].chartmeta.name, "DPN")
	t:eq(charts[2].chartmeta.inputmode, "14key2scratch")
end

---@param t testing.T
function test.uses_metadata_ident_for_2dx_bank(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		iidx_song = {
			song_id = 1234,
			title = "Fixture",
			idents = {
				SPN = string.byte("a"),
				DPN = string.byte("2"),
			},
		},
	}))

	t:tdeq(charts[1].chart.resources["2dx"]["01234/01234a.2dx"], {"01234/01234a.2dx", "01234a.2dx"})
	t:tdeq(charts[2].chart.resources["2dx"]["01234/012342.2dx"], {"01234/012342.2dx", "012342.2dx"})
end

---@param t testing.T
function test.uses_base_2dx_bank_for_zero_ident(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		iidx_song = {
			song_id = 1234,
			title = "Fixture",
			idents = {
				SPN = string.byte("0"),
			},
		},
	}))

	t:tdeq(charts[1].chart.resources["2dx"]["01234/01234.2dx"], {"01234/01234.2dx", "01234.2dx"})
end

---@param t testing.T
function test.uses_metadata_bga_video(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		iidx_song = {
			song_id = 1234,
			title = "Fixture",
			bga_delay = -120,
			bga_filename = "01234",
			levels = {
				SPN = 3,
				DPN = 4,
			},
		},
	}))

	local chart = charts[1].chart
	t:tdeq(chart.resources.image["01234.mp4"], {"01234.mp4"})

	local note = assert(find_bga_note(chart))
	t:eq(note.column, "bga")
	t:eq(assert(note.data.images)[1][1], "01234.mp4")
	t:aeq(note:getTime(), -2, 0.0001)
end

---@param t testing.T
function test.decode_extracted_chart_fixture(t)
	local charts = assert(ChartFactory:getCharts("01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		iidx_song = {
			song_id = 1234,
			title = "Extracted",
			artist = "Artist",
			genre = "Genre",
			levels = {
				SPN = 3,
				DPN = 4,
			},
		},
	}))

	t:eq(#charts, 2)
	t:eq(charts[1].chartmeta.title, "Extracted")
	t:eq(charts[1].chartmeta.inputmode, "7key1scratch")
	t:eq(charts[2].chartmeta.inputmode, "14key2scratch")
end

---@param t testing.T
function test.decode_selected_index(t)
	local charts = assert(ChartFactory:getCharts("01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		selected_index = 2,
		iidx_song = {
			song_id = 1234,
			title = "Selected",
			levels = {
				SPN = 3,
				DPN = 4,
			},
		},
	}))

	t:eq(#charts, 1)
	t:eq(charts[1].chartmeta.index, 2)
	t:eq(charts[1].chartmeta.name, "DPN")
	t:eq(charts[1].chartmeta.inputmode, "14key2scratch")
end

---@param t testing.T
function test.tap_note_counts(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.sampleChart(), nil, {
		song_id = 1234,
		iidx_song = {
			song_id = 1234,
			title = "Fixture",
			levels = {
				SPN = 3,
				DPN = 4,
			},
		},
	}))

	local counts = {}
	for _, chart_chartmeta in ipairs(charts) do
		local count = 0
		for _, note in ipairs(chart_chartmeta.chart.notes.notes) do
			if note.type == "tap" then
				count = count + 1
			end
		end
		counts[chart_chartmeta.chartmeta.name] = count
	end

	t:eq(counts.SPN, 2)
	t:eq(counts.DPN, 2)
end

---@param t testing.T
function test.positive_note_duration_creates_hold(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 3000, type = 12, lane = 0, value = 0},
			{tick = 600, type = 2, lane = 3, value = 42},
			{tick = 750, type = 0, lane = 3, value = 1125},
		},
	}), nil, {song_id = 1234}))

	t:eq(charts[1].chartmeta.tempo, 150)

	local linked_notes = charts[1].chart.notes:getLinkedNotes()
	local hold
	for _, note in ipairs(linked_notes) do
		if note:isLong() then
			hold = note
			break
		end
	end
	assert(hold)
	assert(hold.endNote)
	t:eq(hold.startNote.type, "hold")
	t:eq(hold.startNote.weight, 1)
	t:eq(hold.endNote.type, "hold")
	t:eq(hold.endNote.weight, -1)
	t:eq(hold.startNote.column, "key4")
	t:eq(#charts[1].chart.notes:getColumnLinkedNotes().key4, 1)
	t:eq(assert(hold.startNote.data.sounds)[1][1], "42")
	t:eq(hold.endNote.data.sounds, nil)
	t:aeq(hold.startNote:getTime(), 0.8, 0.0001)
	t:aeq(hold.endNote:getTime(), 2, 0.0001)
end

---@param t testing.T
function test.multi_spin_scratch_segments_are_chained_holds(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 300, type = 2, lane = 7, value = 42},
			{tick = 750, type = 0, lane = 107, value = 375},
			{tick = 1125, type = 0, lane = 107, value = 375},
		},
	}), nil, {song_id = 1234}))

	---@type chart.LinkedNote[]
	local holds = {}
	for _, note in ipairs(charts[1].chart.notes:getLinkedNotes()) do
		if note:isLong() then
			holds[#holds + 1] = note
		end
	end
	local scratch = charts[1].chart.notes:getColumnLinkedNotes().scratch1
	t:eq(#scratch, 3)
	t:eq(scratch[3].startNote.type, "tap")
	t:aeq(scratch[3].startNote:getTime(), 1.6, 0.0001)
	t:eq(#holds, 2)
	t:eq(holds[1].startNote.column, "scratch1")
	t:eq(holds[2].startNote.column, "scratch1")
	t:aeq(holds[1].startNote:getTime(), 0.8, 0.0001)
	t:aeq(holds[1].endNote:getTime(), 1.2, 0.0001)
	t:aeq(holds[2].startNote:getTime(), 1.2, 0.0001)
	t:aeq(holds[2].endNote:getTime(), 1.6, 0.0001)
	t:eq(assert(holds[2].startNote.data.sounds)[1][1], "42")
end

---@param t testing.T
function test.scratch_tail_tap_plays_backspin_sound(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		DPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 300, type = 3, lane = 7, value = 42},
			{tick = 600, type = 1, lane = 7, value = 300},
			{tick = 750, type = 3, lane = 7, value = 43},
			{tick = 900, type = 0, lane = 7, value = 0},
			{tick = 1200, type = 1, lane = 7, value = 0},
		},
	}), nil, {song_id = 1234}))

	local columns = charts[1].chart.notes:getColumnLinkedNotes()
	t:eq(#columns.scratch1, 1)
	local scratch = columns.scratch2
	t:eq(#scratch, 3)
	local hold, tap, next_tap = scratch[1], scratch[2].startNote, scratch[3].startNote
	local tail = assert(hold.endNote)
	t:tdeq(hold.startNote.data.sounds, {{"42", 1}})
	t:eq(tail.data.sounds, nil)
	t:eq(tap.type, "tap")
	t:eq(tap:getTime(), tail:getTime())
	t:tdeq(tap.data.sounds, {{"43", 1}})
	t:tdeq(next_tap.data.sounds, {{"43", 1}})
end

---@param t testing.T
function test.note_duration_is_not_a_keysound_id(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 300, type = 0, lane = 1, value = 300},
		},
	}), nil, {song_id = 1234}))

	local hold
	for _, note in ipairs(charts[1].chart.notes:getLinkedNotes()) do
		if note:isLong() then
			hold = note
			break
		end
	end
	assert(hold)
	t:eq(hold.startNote.data.sounds, nil)
end

---@param t testing.T
function test.missing_intro_barlines(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 1, value = 182},
			{tick = 10549, type = 7, lane = 0, value = 1},
			{tick = 21099, type = 12, lane = 0, value = 0},
			{tick = 22417, type = 12, lane = 0, value = 0},
		},
	}), nil, {song_id = 1234}))

	t:aeq(assert(find_sound_note(charts[1].chart, "1")):getTime(), 10.549, 0.001)
end

---@param t testing.T
function test.tempo_divisor_changes(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 100, value = 18500},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1297, type = 4, lane = 10, value = 925},
			{tick = 1297, type = 12, lane = 0, value = 0},
			{tick = 3892, type = 12, lane = 0, value = 0},
			{tick = 3892, type = 7, lane = 0, value = 1},
		},
	}), nil, {song_id = 1234}))

	t:eq(charts[1].chartmeta.tempo, 185)
	t:aeq(assert(find_sound_note(charts[1].chart, "1")):getTime(), 3.892, 0.001)
end

---@param t testing.T
function test.tempo_changes_inside_measure(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 100, value = 9250},
			{tick = 0, type = 5, lane = 32, value = 23},
			{tick = 648, type = 7, lane = 0, value = 1},
			{tick = 1297, type = 4, lane = 100, value = 2312},
			{tick = 1784, type = 7, lane = 0, value = 2},
			{tick = 2270, type = 4, lane = 100, value = 9250},
			{tick = 2594, type = 12, lane = 0, value = 0},
			{tick = 2594, type = 7, lane = 0, value = 3},
		},
	}), nil, {song_id = 1234}))

	local chart = charts[1].chart
	t:aeq(assert(find_sound_note(chart, "1")):getTime(), 0.648, 0.001)
	t:aeq(assert(find_sound_note(chart, "2")):getTime(), 1.784, 0.001)
	t:aeq(assert(find_sound_note(chart, "3")):getTime(), 2.594, 0.001)
end

---@param t testing.T
function test.off_grid_ticks_stay_inside_measure(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 1499, type = 2, lane = 0, value = 1},
			{tick = 1499, type = 0, lane = 0, value = 0},
		},
	}), nil, {song_id = 1234}))

	local chart = charts[1].chart
	local note = assert(find_sound_note(chart, "1"))

	t:aeq(note:getTime(), 1.5989, 0.0001)
end

---@param t testing.T
function test.meter_events_change_measure_duration(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 160},
			{tick = 0, type = 5, lane = 4, value = 3},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1125, type = 12, lane = 0, value = 0},
			{tick = 1125, type = 5, lane = 4, value = 4},
			{tick = 2725, type = 12, lane = 0, value = 0},
			{tick = 1125, type = 2, lane = 0, value = 1},
			{tick = 1125, type = 0, lane = 0, value = 0},
			{tick = 2725, type = 2, lane = 1, value = 2},
			{tick = 2725, type = 0, lane = 1, value = 0},
		},
	}), nil, {song_id = 1234}))

	local chart = charts[1].chart
	local first_note = assert(find_sound_note(chart, "1"))
	local second_note = assert(find_sound_note(chart, "2"))

	t:aeq(first_note:getTime(), 1.125, 0.0001)
	t:aeq(second_note:getTime(), 2.625, 0.0001)
end

---@param t testing.T
function test.keysound_events_attach_to_notes(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 600, type = 2, lane = 3, value = 42},
			{tick = 750, type = 0, lane = 3, value = 0},
		},
	}), nil, {song_id = 1234}))

	local chart = charts[1].chart
	local tap_count = 0
	for _, note in ipairs(chart.notes.notes) do
		if note.type == "tap" then
			tap_count = tap_count + 1
		end
	end

	t:eq(tap_count, 1)
	t:eq(assert(find_sound_note(chart, "42")).column, "key4")
end

---@param t testing.T
function test.zero_value_notes_inherit_lane_keysound(t)
	local charts = assert(ChartFactory:getCharts("01234/01234.1", Fixtures.chart1({
		SPN = {
			{tick = 0, type = 4, lane = 0, value = 150},
			{tick = 0, type = 12, lane = 0, value = 0},
			{tick = 1500, type = 12, lane = 0, value = 0},
			{tick = 600, type = 2, lane = 3, value = 42},
			{tick = 750, type = 0, lane = 3, value = 0},
			{tick = 900, type = 0, lane = 3, value = 0},
		},
	}), nil, {song_id = 1234}))

	local chart = charts[1].chart
	local sounds = {}
	for _, note in ipairs(chart.notes.notes) do
		if note.type == "tap" then
			sounds[#sounds + 1] = assert(note.data.sounds)[1][1]
		end
	end

	t:tdeq(sounds, {"42", "42"})
end

return test
