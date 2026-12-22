local TestChartFactory = require("sea.chart.TestChartFactory")
local ComputeContext = require("sea.compute.ComputeContext")
local ReplayBase = require("sea.replays.ReplayBase")
local InputMode = require("chart.core.InputMode")
local chart_samples = require("sea.chart.samples.Samples")

local test = {}

---@param t testing.T
function test.modifier_reorder(t)
	local ctx = ComputeContext()
	local rb = ReplayBase()
	local im = InputMode("4key")

	rb.modifiers = {
		{id = 14, value = "key", version = 0}, -- alternate
		{id = 16, value = "all", version = 0}, -- mirror all
		{id = 11, value = 4, version = 0}, -- automap 4
		{id = 15, value = 2, version = 0}, -- shift 2
		{id = 15, value = -1, version = 0}, -- shift -1
	}
	rb.columns_order = {4, 3, 2, 1}

	ctx:applyModifierReorder(rb, im)

	t:tdeq(rb.modifiers, {
		{id = 14, value = "key", version = 0},
		{id = 16, value = "all", version = 0},
		{id = 11, value = 4, version = 0},
	})
	t:tdeq(rb.columns_order, {3, 2, 1, 4})
end

---@param t testing.T
function test.swap_modifier_keeps_notes_for_next_modifier(t)
	local sample = chart_samples[1]
	local ctx = ComputeContext()
	assert(ctx:fromFileData(sample.name, sample.data, 1))
	local count = #ctx.chart.notes:getLinkedNotes()

	local rb = ReplayBase()
	rb.modifiers = {
		{id = 16, value = "all", version = 0}, -- mirror all
		{id = 14, value = "key", version = 0}, -- alternate
	}
	ctx:computeBase(rb)

	t:assert(count > 0)
	t:eq(#ctx.chart.notes:getLinkedNotes(), count)
end

---@param t testing.T
function test.long_notes_keep_only_the_start(t)
	for _, tap_only in ipairs({true, false}) do
		local ctx = ComputeContext()
		local data = chart_samples[1].data:gsub("1011 =0", "2011 =0"):gsub("0100 %+1/4", "3100 +1/4", 1)
		assert(ctx:fromFileData("chart.sph", data, 1))
		local chart = assert(ctx.chart)
		local count = #chart.notes:getLinkedNotes()
		local hold = chart.notes:getLinkedNotes()[1]
		local tail = assert(hold.endNote)
		local rb = ReplayBase()
		rb.tap_only = tap_only
		if not tap_only then
			rb.modifiers = {{id = 9, version = 0}} -- NoLongNote
		end
		ctx:computeBase(rb)

		t:eq(#chart.notes:getNotes(), count)
		t:eq(chart.notes:get(tail.visualPoint, tail.column), nil)
		t:eq(chart.notes:getNotes()[1], hold.startNote)
		t:eq(hold.startNote.type, "tap")
		t:eq(hold.startNote.weight, 0)
	end
end

---@param t testing.T
function test.rizu_uses_playback_times(t)
	local ctx = ComputeContext()
	---@param rate number
	---@return chart.Chart
	local function stream(rate)
		local notes = {} ---@type {time: number, column: integer, end_time: number?}[]
		for i = 0, 191 do
			local time = i / 8
			notes[i + 1] = {
				time = time / rate,
				column = i % 4 + 1,
				end_time = i % 5 == 0 and (time + 0.375) / rate or nil,
			}
		end
		return TestChartFactory():create("4key", notes).chart
	end

	local chart = stream(1)
	local base = ctx:computeChartdiff(chart, 1)
	for _, rate in ipairs({0.75, 1.5}) do
		local played = ctx:computeChartdiff(chart, rate)
		local expected = ctx:computeChartdiff(stream(rate), 1)
		t:ne(played.rizu_diff, base.rizu_diff)
		t:aeq(played.rizu_diff, expected.rizu_diff, 1e-9)
		t:eq(played.pattern_bpm_1, expected.pattern_bpm_1)
		t:eq(played.duration, base.duration)
	end
end

return test
