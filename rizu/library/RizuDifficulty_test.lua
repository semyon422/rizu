local RizuDifficulty = require("rizu.library.RizuDifficulty")

local test = {}

---The pattern of calc/rizu_difficulty.py's pattern().
---@param keys integer
---@return {time: number, column: integer, end_time: number?}[]
local function pattern(keys)
	---@type {time: number, column: integer, input: string?, end_time: number?}[]
	local notes = {}
	for i = 0, 399 do
		notes[i + 1] = {time = i * 0.0625 + i % 3 * 0.01, column = (i * 5 + math.floor(i / 7)) % keys + 1}
	end
	return notes
end

---@param inputmode string
---@return integer
local function keys_of(inputmode)
	local layout = RizuDifficulty.layouts[inputmode]
	return layout.columns and #layout.columns or #layout.groups
end

function test.calculator_families(t)
	local layouts = RizuDifficulty.layouts
	for keys = 1, 36 do
		local layout = layouts[keys .. "key"]
		local base = keys <= 5 and layouts["4key"] or keys <= 10 and layouts["7key1scratch"] or layouts["14key2scratch"]
		t:eq(layout.params, base.params)
		t:eq(layout.map, base.map)
		t:eq(layout.ln, base.ln)
	end
end

-- Python ratings with each family's parameters and game display mapping.
function test.matches_python(t)
	local expected = {
		["4key"] = 17.484126101513173,
		["5key"] = 28.90064920280899,
		["6key"] = 12.658554988792897,
		["7key"] = 10.492363855095823,
		["7key1scratch"] = 11.513458889137713,
		["8key"] = 11.821973451394165,
		["9key"] = 9.388482684462952,
		["10key"] = 13.8203914702873,
		["14key2scratch"] = 10.618113628813708,
		["18key2scratch"] = 10.749470106456242,
		["36key2scratch"] = 11.123075242856633,
	}
	for inputmode, value in pairs(expected) do
		t:aeq(RizuDifficulty.rate(pattern(keys_of(inputmode)), inputmode), value, 1e-9)
	end
end

-- 400 two-key chords at 100 ms, cycling through 12, 23, 34, 41.
---@param t testing.T
function test.chordjacks(t)
	local notes = {}
	for i = 0, 399 do
		for c = 1, 4 do
			if c == i % 4 + 1 or c == (i + 1) % 4 + 1 then
				table.insert(notes, {time = i / 10, column = c})
			end
		end
	end
	t:aeq(RizuDifficulty.rate(notes, "4key"), 23.476726048177603, 1e-9)
end

-- Two simultaneous stairs at 50 ms. Hand rows merge, but each chord is one burst onset.
function test.burst_stairs(t)
	local notes = {}
	local expected = {[3] = 0.553504662950323, [4] = 0.6743122495494885, [12] = 2.654670859302214, [13] = 3.01542107158012}
	for i = 0, 12 do
		table.insert(notes, {time = i * 0.05, column = 1 + i % 3})
		table.insert(notes, {time = i * 0.05, column = 5 + i % 3})
		if expected[i + 1] then
			t:aeq(RizuDifficulty.rate(notes, "7key"), expected[i + 1], 1e-9)
		end
	end
	local curve = assert(RizuDifficulty.rateCurve(notes, "7key"))
	t:aeq(curve[1].rice, 1.3330063296794652, 1e-9)
	t:aeq(curve[3].rice, 3.3450955407869483, 1e-9)
end

---The pattern of calc/ln_difficulty.py's pattern(): every even note held until 50 ms before the next note of its column.
---@param keys integer
---@return {time: number, column: integer, end_time: number?}[]
local function ln_pattern(keys)
	local notes = pattern(keys)
	for i = 1, #notes, 2 do
		for j = i + 1, #notes do
			if notes[j].column == notes[i].column then
				notes[i].end_time = notes[j].time - 0.05
				break
			end
		end
	end
	return notes
end

-- expected rating, short-note rating and LN level from `python3 -m calc.ln_difficulty`
function test.matches_python_ln(t)
	local expected = {['4key'] = {25.37457536269095, 17.484126101513173, 18.389519006849213}, ['6key'] = {25.696007842254676, 12.658554988792897, 24.62825400249627}, ['7key'] = {20.172114238191835, 10.492363855095823, 19.177667177119492}}
	for inputmode, values in pairs(expected) do
		local total, rice, ln = RizuDifficulty.rate(ln_pattern(keys_of(inputmode)), inputmode)
		t:aeq(total, values[1], 1e-9)
		t:aeq(rice, values[2], 1e-9)
		t:aeq(ln, values[3], 1e-9)
	end
end

-- without long notes the rating is the short-note rating
function test.no_ln(t)
	local total, rice, ln = RizuDifficulty.rate(pattern(4), "4key")
	t:eq(total, rice)
	t:eq(ln, 0)
end

-- every window has a difficulty, and the LN curve adds to the short-note one
function test.curve(t)
	local curve = assert(RizuDifficulty.rateCurve(pattern(4), "4key"))
	t:assert(#curve > 0)
	for i, point in ipairs(curve) do
		t:assert(point.end_time > point.time)
		t:assert(point.difficulty >= 0)
		if i > 1 then t:assert(point.time > curve[i - 1].time) end
	end
	t:assert(curve[1].difficulty > 0)
	t:eq(RizuDifficulty.rateCurve(pattern(4), "37key"), nil)
	t:eq(#assert(RizuDifficulty.rateCurve({}, "4key")), 0)

	local ln_curve, rice = RizuDifficulty.rateCurve(ln_pattern(4), "4key")
	local _, expected = RizuDifficulty.rate(ln_pattern(4), "4key")
	t:eq(rice, expected)
	assert(ln_curve)
	local has_ln = false
	for _, point in ipairs(ln_curve) do
		if point.ln > 0 then has_ln = true end
	end
	t:assert(has_ln)
end

---@param notes {time: number, column: integer}[]
---@param f fun(column: integer, i: integer): integer column and the note's index in it to the new column
---@return {time: number, column: integer}[]
local function remap(notes, f)
	---@type {time: number, column: integer}[], {[integer]: integer}
	local out, count = {}, {}
	for i, n in ipairs(notes) do
		count[n.column] = (count[n.column] or 0) + 1
		out[i] = {time = n.time, column = f(n.column, count[n.column])}
	end
	return out
end

-- 12K is 14K+2 with the right hand from key8, 3K is the first three 4K columns, 7K is 7K+1 with an empty scratch
-- (its last column) and 6K is 7K without the middle key
function test.mapped_columns(t)
	local notes = pattern(12)
	local as_14k = remap(notes, function(c) return c <= 6 and c or c + 1 end)
	t:aeq(RizuDifficulty.rate(notes, "12key"), RizuDifficulty.rate(as_14k, "14key2scratch"), 1e-9)
	local as_18k = remap(pattern(15), function(c) return c <= 8 and c or c + 1 end)
	t:aeq(RizuDifficulty.rate(pattern(15), "15key"), RizuDifficulty.rate(as_18k, "18key2scratch"), 1e-9)
	local as_36k = remap(pattern(20), function(c) return c <= 10 and c or c + 8 end)
	t:aeq(RizuDifficulty.rate(pattern(20), "20key"), RizuDifficulty.rate(as_36k, "36key2scratch"), 1e-9)
	t:aeq(RizuDifficulty.rate(pattern(3), "3key"), RizuDifficulty.rate(pattern(3), "4key"), 1e-9)
	t:aeq(RizuDifficulty.rate(pattern(7), "7key"), RizuDifficulty.rate(pattern(7), "7key1scratch"), 1e-9)
	local as_7k = remap(pattern(6), function(c) return c <= 3 and c or c + 1 end)
	t:aeq(RizuDifficulty.rate(pattern(6), "6key"), RizuDifficulty.rate(as_7k, "7key"), 1e-9)
	t:ne(RizuDifficulty.rate(pattern(8), "7key1scratch"), RizuDifficulty.rate(pattern(7), "7key"))
end

-- 2K is 4K with each key's notes alternating between two columns
function test.alternated_columns(t)
	local notes = pattern(2)
	local as_4k = remap(notes, function(c, i) return (c - 1) * 2 + (i - 1) % 2 + 1 end)
	t:aeq(RizuDifficulty.rate(notes, "2key"), RizuDifficulty.rate(as_4k, "4key"), 1e-9)
	t:ne(RizuDifficulty.rate(notes, "2key"), RizuDifficulty.rate(notes, "4key"))
end

-- 1K is 4K with its notes alternating between the four columns
function test.one_key(t)
	local notes = pattern(1)
	local as_4k = remap(notes, function(_, i) return (i - 1) % 4 + 1 end)
	t:aeq(RizuDifficulty.rate(notes, "1key"), RizuDifficulty.rate(as_4k, "4key"), 1e-9)
	t:ne(RizuDifficulty.rate(notes, "1key"), RizuDifficulty.rate(notes, "4key"))
end

function test.unrated(t)
	t:eq(RizuDifficulty.rate(pattern(4), "37key"), nil)
	t:eq(RizuDifficulty.rate({}, "4key"), 0)
end

function test.dan(t)
	local dan = RizuDifficulty.dan
	t:eq(dan(21.15, "4key", "jacks"), "6th")
	t:eq(dan(20.66, "4key", "technical"), "6th")
	t:eq(dan(22.33, "4key", "speed"), "6th")
	t:eq(dan(22.77, "4key", "stamina"), "6th")
	t:eq(dan(21.70, "7key", "speed"), "7th")
	t:eq(dan(21.70, "7key", "jacks"), "6th-")
	t:eq(dan(10.51, "7key", "jacks"), "0th")
	t:eq(dan(11.34, "7key", "jacks"), "1st")
	t:eq(dan(29, "7key", "speed"), "10th+")
	t:eq(dan(29.4, "7key", "speed"), "Gamma-")
	t:eq(dan(0, "4key", "technical"), "Intro")
	t:eq(dan(36.30, "4key", "technical"), "Zeta")
	t:eq(dan(41.71, "4key", "stamina"), "Eta")
	t:eq(dan(100, "4key", "stamina"), "Eta+")
	t:eq(dan(100, "7key", "stamina"), "Zenith+")
	t:eq(dan(20, "37key", "speed"), nil)
	t:eq(dan(20, "4key", nil), nil)
end

return test
