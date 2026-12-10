local pattern_classifier = require("chart.scoring.pattern_classifier")

local test = {}

---Rows on a 1/4 grid at a BPM for 12 s, columns from a list of rows repeated in order.
---@param bpm number
---@param pattern integer[][]
---@return {time: number, column: integer}[]
local function chart(bpm, pattern)
	local notes = {}
	local dt = 15 / bpm
	local i = 0
	while i * dt < 12 do
		for _, column in ipairs(pattern[i % #pattern + 1]) do
			table.insert(notes, {time = i * dt, column = column})
		end
		i = i + 1
	end
	return notes
end

---@param sections chart.scoring.pattern_classifier.Section[]
---@return string
local function top(sections)
	local best, value = "", -1
	for label, v in pairs(sections[1].patterns) do
		if v > value then
			best, value = label, v
		end
	end
	return best
end

---Checks the top label of a pattern on the MSD/Prism models; models of hand-made examples (`calc.tune_patterns mine`)
---have their own labels.
---@param t table
---@param inputmode string
---@param want string
---@param notes {time: number, column: integer}[]
local function expect(t, inputmode, want, notes)
	local model = require(inputmode == "4key" and "chart.scoring.pattern_classifier_4k" or "chart.scoring.pattern_classifier_7k") --[[@as chart.scoring.pattern_classifier.Model]]
	if model.source == "examples" then
		return
	end
	t:eq(top(assert(pattern_classifier.analyze(notes, inputmode))), want)
end

function test.sections(t)
	local notes = chart(180, {{1}, {2}, {3}, {4}})
	t:eq(#pattern_classifier.starts(notes), 3)
	t:eq(#pattern_classifier.features(notes, 4, 0), #pattern_classifier.FEATURES)
	t:eq(pattern_classifier.analyze(notes, "3key"), nil)
end

function test.no_sections_for_a_bogus_span(t)
	t:eq(#pattern_classifier.starts({{time = -2147483.648}, {time = 23}}), 0)
end

function test.bpm(t)
	local sections = assert(pattern_classifier.analyze(chart(180, {{1}, {3}, {2}, {4}}), "4key"))
	t:assert(math.abs(sections[1].bpm - 180) < 0.01)
	t:eq(assert(pattern_classifier.analyze({{time = 0, column = 1}}, "4key"))[1].bpm, nil)
end

function test.labels_4k(t)
	expect(t, "4key", "stream", chart(200, {{1}, {3}, {2}, {4}, {1}, {3}, {4}, {2}}))
	expect(t, "4key", "jumpstream", chart(190, {{1, 2}, {4}, {1}, {2, 3}, {4}, {1, 3}, {2}, {3, 4}}))
	expect(t, "4key", "handstream", chart(170, {{1, 2, 4}, {3}, {1, 2, 3}, {4}, {2, 3, 4}, {1}}))
	expect(t, "4key", "jackspeed", chart(190, {{1}, {1}, {2}, {2}, {4}, {4}, {3}, {3}}))
	expect(t, "4key", "chordjack", chart(150, {{1, 2, 4}, {1, 3}, {2, 3, 4}, {2, 4}}))
end

function test.labels_7k(t)
	expect(t, "7key", "stream", chart(220, {{1}, {3}, {5}, {7}, {2}, {4}, {6}, {4}}))
	expect(t, "7key", "jumpstream", chart(170, {{1, 3}, {5, 7}, {2, 4}, {6}, {1, 5}, {3, 7}, {2, 6}, {4}}))
	expect(t, "7key", "chordjack", chart(140, {{1, 2, 5}, {2, 5, 6}, {1, 5, 7}, {2, 3, 5}}))
end

function test.reads_only_keymodes_with_a_model(t)
	t:eq(pattern_classifier.canAnalyze("4key"), true)
	t:eq(pattern_classifier.canAnalyze("5key"), true, "5K reads as 7K")
	t:eq(pattern_classifier.canAnalyze("6key"), true, "6K reads as 7K")
	t:eq(pattern_classifier.canAnalyze("7key"), true)
	t:eq(pattern_classifier.canAnalyze("7key1scratch"), true)
	t:eq(pattern_classifier.canAnalyze("8key"), true, "8K reads as 10K")
	t:eq(pattern_classifier.canAnalyze("9key"), true, "9K reads as 10K")
	t:eq(pattern_classifier.canAnalyze("10key"), true)
	t:eq(pattern_classifier.canAnalyze("11key"), true, "11K reads as 14K")
	t:eq(pattern_classifier.canAnalyze("12key"), true, "12K reads as 14K")
	t:eq(pattern_classifier.canAnalyze("13key"), true, "13K reads as 14K")
	t:eq(pattern_classifier.canAnalyze("14key"), true)
	t:eq(pattern_classifier.canAnalyze("14key2scratch"), true, "14K+2S reads as 14K")
	t:eq(pattern_classifier.canAnalyze("1osu"), false)
	t:eq(pattern_classifier.canAnalyze("3key"), false, "3K has no model to borrow")
	t:eq(pattern_classifier.canAnalyze("15key"), false, "15K has no model to borrow")
end

-- A borrowed keymode reads exactly as its model keymode with the empty columns in the middle: the left hand at
-- the left, the right hand at the right, a middle key in the middle (or just after the left hand for 10K/14K).
function test.borrowed_keymodes_read_as_their_model(t)
	---@type {[1]: string, [2]: string, [3]: integer[], [4]: fun(column: integer): integer}[]
	local cases = {
		{"5key", "7key", {1, 2, 3, 4, 5}, function(c) return c <= 2 and c or c == 3 and 4 or c + 2 end},
		{"6key", "7key", {1, 2, 3, 4, 5, 6}, function(c) return c <= 3 and c or c + 1 end},
		{"8key", "10key", {1, 2, 3, 4, 5, 6, 7, 8}, function(c) return c <= 4 and c or c + 2 end},
		{"9key", "10key", {1, 2, 3, 4, 5, 6, 7, 8, 9}, function(c) return c <= 5 and c or c + 1 end},
		{"11key", "14key", {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11}, function(c) return c <= 6 and c or c + 3 end},
		{"12key", "14key", {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}, function(c) return c <= 6 and c or c + 2 end},
		{"13key", "14key", {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13}, function(c) return c <= 7 and c or c + 1 end},
	}
	for _, case in ipairs(cases) do
		local source, target, columns, to_target = case[1], case[2], case[3], case[4]
		local pattern = {} ---@type integer[][]
		for _, column in ipairs(columns) do
			table.insert(pattern, {column})
		end
		local notes = chart(180, pattern)
		local as_target = {} ---@type {time: number, column: integer}[]
		for i, note in ipairs(notes) do
			as_target[i] = {time = note.time, column = to_target(note.column)}
		end
		local a = assert(pattern_classifier.analyze(notes, source))
		local b = assert(pattern_classifier.analyze(as_target, target))
		t:eq(#a, #b, source)
		t:tdeq(a[1].patterns, b[1].patterns, source)
		t:tdeq(a[1].skillsets, b[1].skillsets, source)
	end
end

function test.without_scratch_counts_keys(t)
	local notes = {{time = 0, column = 1}, {time = 0, column = 10}}
	local keys, columns = pattern_classifier.without_scratch(notes, "10key")
	t:eq(columns, 10)
	t:eq(#keys, 2)
	keys, columns = pattern_classifier.without_scratch({
		{time = 0, column = 1}, {time = 0, column = 14}, {time = 0, column = 15}, {time = 0, column = 16},
	}, "14key2scratch")
	t:eq(columns, 14)
	t:eq(#keys, 2)
	t:eq(keys[2].column, 14)
end

function test.scratch_is_ignored(t)
	local keys = chart(170, {{1, 3}, {5, 7}, {2, 4}, {6}, {1, 5}, {3, 7}, {2, 6}, {4}})
	local with_scratch = {}
	for i, note in ipairs(keys) do
		table.insert(with_scratch, note)
		if i % 3 == 0 then
			table.insert(with_scratch, {time = note.time, column = 8}) -- scratch1 is the 8th column of 7key1scratch
		end
	end
	local a = assert(pattern_classifier.analyze(keys, "7key"))
	local b = assert(pattern_classifier.analyze(with_scratch, "7key1scratch"))
	t:eq(#b, #a)
	t:tdeq(b[1].patterns, a[1].patterns)
	t:tdeq(b[1].skillsets, a[1].skillsets)
end

function test.models_label_every_skillset(t)
	for _, inputmode in ipairs({"4key", "5key", "6key", "7key", "8key", "9key", "10key", "11key", "12key", "13key", "14key"}) do
		local sections = assert(pattern_classifier.analyze(chart(180, {{1}, {3}, {2}, {4}}), inputmode))
		for _, name in ipairs(pattern_classifier.SKILLSETS) do
			t:ne(sections[1].skillsets[name], nil, inputmode .. " " .. name)
			t:eq(sections[1].patterns[name], nil, inputmode .. " " .. name .. " is not a pattern")
		end
	end
end

return test
