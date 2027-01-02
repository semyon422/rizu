-- SPDX-License-Identifier: Unlicense
-- This file is released into the public domain, unlike the rest of the repository (GPL-3.0).
-- Anyone may copy, modify, publish, use, sell or distribute it, in source or compiled form, for any purpose, with no
-- warranty. See https://unlicense.org.

local rizucalc = require("chart.scoring.rizucalc")
local rizucalc_ln = require("chart.scoring.rizucalc_ln")

---Each family shares short-note parameters, display scale and long-note settings.
---1K–5K use raw ratings from the 4K Dan and SRR fit. 6K–10K and 7K+1 use the BMS scale
---from 7k_model.json (Starlight 1–12, Satellite 13–25, Stella 26–38).
---11K–36K and double play use the 14K+2 fit (IIDX 1–12, DP sl0–12, DP st0–6).
---The short-note rating counts holds as taps. The LN level adds hold difficulty.
---@class rizu.library.RizuDifficulty
local RizuDifficulty = {version = 21}

---@param raw number
---@return number
local function identity(raw)
	return raw
end

---@param a number
---@param b number
---@return fun(raw: number): number
local function sqrt_linear(a, b)
	return function(raw)
		return raw > 0 and math.max(a * math.sqrt(raw) + b, 0) or 0
	end
end

---Piecewise linear through the knots (xs[i], ys[i]), extended with the outer slopes.
---@param xs number[]
---@param ys number[]
---@return fun(raw: number): number
local function piecewise(xs, ys)
	return function(raw)
		if raw <= 0 then
			return 0
		end
		local i = 1
		while i < #xs - 1 and raw > xs[i + 1] do
			i = i + 1
		end
		return math.max(ys[i] + (raw - xs[i]) * (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]), 0)
	end
end

-- Parameters, groups and cross follow diff_calc/rizucalc.py's LAYOUTS.
---@type {[string]: chart.scoring.rizucalc.Layout}
RizuDifficulty.layouts = {
	["4key"] = {
		chordjacks = {overlap = 0.15, repeats = 0.05},
		groups = {1, 1, 2, 2},
		cross = {0.125, 0.125, 0.125},
		params = {window = 0.1, min_dt = 0.08, chord = 0, jack = 2, tech = 0, bins = 24, max_dt = 0.25, power = 6, tau = 5, stamina = 0.1, long_tau = 1920, long_stamina = 0.1, reference_nps = 20, speed_exp = 1, pattern = 0, cross = 1, anchor = 0, density = 1.5, short_notes = 60, group_power = 4, delay = 0.03, bracket = 0, roll = 0, burst = 0.1},
		map = identity,
	},
	-- scratch, S D F, thumb, J K L: the scratch is on the left hand
	["7key1scratch"] = {
		groups = {1, 1, 1, 1, 3, 2, 2, 2},
		cross = {0.35, 0.35, 0.25, 0.225, 0.225, 0.25, 0.35},
		params = {window = 0.25, min_dt = 0.1, chord = 0, jack = 0.5, tech = 0.025, bins = 12, max_dt = 0.25, power = 6, tau = 1, stamina = 8, long_tau = 120, long_stamina = 0.1, reference_nps = 20, speed_exp = 0.7, pattern = 0.1, cross = 0, anchor = 0, density = 0.5, short_notes = 240, group_power = 64, delay = 0.06, bracket = -0.6, roll = 0.9, burst = 0.25},
		map = piecewise(
			{2.290063221079439, 18.196213696297207, 39.16710474378702, 62.16293944339016, 83.49534761616287, 116.12517594251591, 183.59566204897544},
			{1.3655738202922145, 7.377901106755238, 13.489430666336403, 18.73132496309306, 25.88616084884083, 31.20004014095244, 37.17160906066282}
		),
	},
	-- one hand per side: key1-key7 and scratch1, key8-key14 and scratch2
	["14key2scratch"] = {
		groups = {1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 1, 2},
		cross = {1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 0, 0},
		params = {window = 4, min_dt = 0.04, chord = 0.75, jack = 0.5, tech = 0, bins = 24, max_dt = 0.5, power = 4, tau = 10, stamina = 5, long_tau = 480, long_stamina = 0.8, reference_nps = 20, speed_exp = 0.7, pattern = 1, cross = 0.25, anchor = 0, density = 1, short_notes = 240, group_power = 16, delay = 0, bracket = 0, roll = 0},
		map = sqrt_linear(1.294339, -0.152478),
	},
}

-- Printed by `python3 -m calc.ln_difficulty`: the LN level's parameters, calc/ln_difficulty.py's PARAMS and SCALES.
---@type {[string]: chart.scoring.rizucalc_ln.Params}
RizuDifficulty.ln = {
	["4key"] = {min_hold = 0.1, held = 0.5, repress = 0.5, repress_window = 0.5, window = 0.25, group_power = 2, power = 1, curve = 0.35, combine = 2, long_release = 0, long_full = 0.7, scale = 10.810477},
	["7key1scratch"] = {min_hold = 0.08, held = 2, repress = 0, repress_window = 0.2, window = 0.15, group_power = 32, power = 6, curve = 0.7, combine = 3, long_release = 1, long_full = 0.3, scale = 1.555135},
	["7key"] = {min_hold = 0.2, held = 4, repress = 0, repress_window = 0.2, window = 0.25, group_power = 16, power = 4, curve = 0.7, combine = 3, long_release = 1, long_full = 0.7, scale = 2.102133},
}

local layout_4k = RizuDifficulty.layouts["4key"]
local layout_7k1s = RizuDifficulty.layouts["7key1scratch"]
local dp = RizuDifficulty.layouts["14key2scratch"]
layout_4k.ln = RizuDifficulty.ln["4key"]
layout_7k1s.ln = RizuDifficulty.ln["7key1scratch"]
-- Keep the existing MSD-scale LN fit until DP has its own hold reference.
dp.ln = RizuDifficulty.ln["7key"]

---@param base chart.scoring.rizucalc.Layout
---@param groups integer[]
---@param cross number[]
---@return chart.scoring.rizucalc.Layout
local function with_groups(base, groups, cross)
	return {groups = groups, cross = cross, params = base.params, map = base.map, ln = base.ln}
end

-- Odd key counts here give the middle key its own thumb group.
RizuDifficulty.layouts["5key"] = with_groups(layout_4k, {1, 1, 3, 2, 2}, {0.25, 0.225, 0.225, 0.25})
RizuDifficulty.layouts["8key"] = with_groups(layout_7k1s,
	{1, 1, 1, 1, 2, 2, 2, 2}, {0.45, 0.35, 0.25, 0.05, 0.25, 0.35, 0.45})
RizuDifficulty.layouts["9key"] = with_groups(layout_7k1s,
	{1, 1, 1, 1, 3, 2, 2, 2, 2}, {0.45, 0.35, 0.25, 0.275, 0.275, 0.25, 0.35, 0.45})
RizuDifficulty.layouts["10key"] = with_groups(layout_7k1s,
	{1, 1, 1, 1, 1, 2, 2, 2, 2, 2}, {0.55, 0.45, 0.35, 0.25, 0.05, 0.25, 0.35, 0.45, 0.55})

-- One hand per side, followed by the left and right scratches.
for _, keys in ipairs({18, 36}) do
	local half = keys / 2
	---@type integer[], number[]
	local groups, cross = {}, {}
	for i = 1, keys do
		groups[i] = i <= half and 1 or 2
		cross[i] = (i == half or i == keys) and 0 or 1
	end
	groups[keys + 1], groups[keys + 2] = 1, 2
	cross[keys + 1] = 0
	RizuDifficulty.layouts[keys .. "key2scratch"] = with_groups(dp, groups, cross)
end

---A layout that rates its keymode as another one, through the columns its notes go to.
---@param layout chart.scoring.rizucalc.Layout
---@param columns integer[][]
---@return chart.scoring.rizucalc.Layout
local function mapped(layout, columns)
	return {groups = layout.groups, cross = layout.cross, params = layout.params, map = layout.map, ln = layout.ln, columns = columns}
end

-- scratch1 is 7K+1's last column and the layout's first
layout_7k1s.columns = {{2}, {3}, {4}, {5}, {6}, {7}, {8}, {1}}
RizuDifficulty.layouts["7key"] = mapped(layout_7k1s, {{2}, {3}, {4}, {5}, {6}, {7}, {8}})
-- 6K is 7K without the middle key
RizuDifficulty.layouts["6key"] = mapped(layout_7k1s, {{2}, {3}, {4}, {6}, {7}, {8}})

-- 3K on the first three 4K columns
RizuDifficulty.layouts["3key"] = mapped(layout_4k, {{1}, {2}, {3}})
-- 2K is played as 4K with two fingers per key in turn
RizuDifficulty.layouts["2key"] = mapped(layout_4k, {{1, 2}, {3, 4}})
-- 1K is played as 4K with one key's notes going through the four fingers in turn
RizuDifficulty.layouts["1key"] = mapped(layout_4k, {{1, 2, 3, 4}})
-- 11K-14K on the 14K+2 keys without scratches, 15K-18K on 18K+2 and 19K-36K on 36K+2: the left half, the larger one,
-- from the first key, the right half from the layout's middle
for keys = 11, 36 do
	local target = keys <= 14 and 14 or keys <= 18 and 18 or 36
	---@type integer[][]
	local columns = {}
	local left = math.ceil(keys / 2)
	for i = 1, keys do
		columns[i] = {i <= left and i or i - left + target / 2}
	end
	RizuDifficulty.layouts[keys .. "key"] = mapped(RizuDifficulty.layouts[target .. "key2scratch"], columns)
end

---The note times, layout columns and hold ends, as chart.scoring.rizucalc takes them.
---@param notes {time: number, column: integer, input: chart.Column?, end_time: number?}[]
---@param layout chart.scoring.rizucalc.Layout
---@return number[]
---@return integer[]
---@return {[integer]: number}
local function to_columns(notes, layout)
	---@type number[], integer[], {[integer]: number}
	local times, cols, ends = {}, {}, {}
	---@type {[integer]: integer}
	local turn = {}
	for _, note in ipairs(notes) do
		local col = note.column
		local targets = layout.columns and layout.columns[col]
		if targets then
			turn[col] = (turn[col] or 0) % #targets + 1
			col = targets[turn[col]] or col
		end
		table.insert(times, note.time)
		table.insert(cols, col)
		ends[#times] = note.end_time
	end
	return times, cols, ends
end

---Rizu Difficulty of notes sorted by time then column, its short-note rating and its LN level, or nil for keymodes it
---doesn't rate.
---@param notes {time: number, column: integer, input: chart.Column?, end_time: number?}[]
---@param inputmode string
---@return number?
---@return number?
---@return number?
function RizuDifficulty.rate(notes, inputmode)
	local layout = RizuDifficulty.layouts[inputmode]
	if not layout then
		return
	end
	local times, cols, ends = to_columns(notes, layout)
	local rice = layout.map(rizucalc.rate(times, cols, layout))
	local p = assert(layout.ln, "layout without LN parameters")
	local raw = rizucalc_ln.raw(times, cols, ends, layout.groups, p)
	if raw == 0 then
		return rice, rice, 0
	end
	local ln = p.scale * raw ^ p.curve
	return (rice ^ p.combine + ln ^ p.combine) ^ (1 / p.combine), rice, ln
end

---The raw strain of the LN window containing t, 0 if there is none; curve is sorted by time.
---@param curve {time: number, value: number}[]
---@param t number
---@param window number
---@return number
local function strain_at(curve, t, window)
	local lo, hi = 1, #curve
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		if curve[mid].time <= t then
			lo = mid + 1
		else
			hi = mid - 1
		end
	end
	local point = curve[hi]
	if point and t < point.time + window then
		return point.value
	end
	return 0
end

---The chart's difficulty over time, combined from the short-note and LN engines like rate().
---Each point is one short-note window. Its difficulty is comparable between the points of one chart, not to the
---chart's headline rating, since the short-note multiplier is the chart's, not the window's.
---@param notes {time: number, column: integer, input: chart.Column?, end_time: number?}[]
---@param inputmode string
---@return {time: number, end_time: number, difficulty: number, rice: number, ln: number}[]?
---@return number? rice Overall short-note rating.
function RizuDifficulty.rateCurve(notes, inputmode)
	local layout = RizuDifficulty.layouts[inputmode]
	if not layout then
		return
	end
	local times, cols, ends = to_columns(notes, layout)
	local n = #times
	if n == 0 then
		return {}, 0
	end
	---@type {time: number, value: number}[], {time: number, value: number}[]
	local rice_curve, ln_curve = {}, {}
	local raw_rice = rizucalc.rate(times, cols, layout, rice_curve)
	local p = assert(layout.ln, "layout without LN parameters")
	rizucalc_ln.raw(times, cols, ends, layout.groups, p, ln_curve)
	local short = n / (n + layout.params.short_notes)
	local rice_window = layout.params.window
	---@type {time: number, end_time: number, difficulty: number, rice: number, ln: number}[]
	local curve = {}
	for i, point in ipairs(rice_curve) do
		local rice = layout.map(point.value * short)
		local ln_raw = strain_at(ln_curve, point.time + rice_window / 2, p.window)
		local ln = ln_raw > 0 and p.scale * ln_raw ^ p.curve or 0
		curve[i] = {
			time = point.time,
			end_time = point.time + rice_window,
			rice = rice,
			ln = ln,
			difficulty = (rice ^ p.combine + ln ^ p.combine) ^ (1 / p.combine),
		}
	end
	return curve, layout.map(raw_rice)
end

-- REFORM at 1x, tuned short-note ratings from diff_calc/experiments/4k/dan-review.csv.
-- Use Pack 2 6th, Zeta Sample v2 and Final Eta. Columns are jacks, technical, speed, stamina.
---@type {[string]: table<string, number[]>}
RizuDifficulty.dan_tables = {
	["4key"] = {
		["1st"] = {13.00, 11.66, 13.54, 13.59},
		["2nd"] = {15.20, 14.28, 14.45, 14.55},
		["3rd"] = {16.38, 15.55, 15.74, 16.01},
		["4th"] = {18.20, 18.31, 18.37, 18.21},
		["5th"] = {19.78, 19.00, 20.83, 20.05},
		["6th"] = {20.50, 20.66, 21.33, 22.77},
		["7th"] = {21.39, 22.47, 22.44, 23.72},
		["8th"] = {23.55, 23.01, 23.43, 24.90},
		["9th"] = {24.50, 24.25, 24.82, 25.45},
		["10th"] = {25.56, 25.42, 25.72, 26.27},
		Alpha = {26.54, 26.98, 26.56, 27.30},
		Beta = {28.17, 27.59, 27.45, 27.90},
		Gamma = {28.90, 28.83, 29.79, 29.00},
		Delta = {31.64, 31.26, 31.92, 32.75},
		Epsilon = {34.97, 35.15, 36.15, 35.66},
		Zeta = {37.05, 36.30, 35.76, 37.89},
		Eta = {38.13, 37.92, 40.31, 41.71},
	},
	["7key"] = {
		["0th"] = {10.51, 9.93, 10.77, 11.03},
		["1st"] = {11.34, 12.68, 13.76, 13.09},
		["2nd"] = {14.16, 13.98, 15.68, 14.20},
		["3rd"] = {16.39, 16.37, 16.74, 16.32},
		["4th"] = {17.08, 17.39, 16.98, 17.85},
		["5th"] = {19.5, 19.88, 17.75, 19.13},
		["6th"] = {22.41, 21.07, 18.25, 22.28},
		["7th"] = {23.0, 21.80, 21.69, 23.53},
		["8th"] = {23.63, 24.27, 26.27, 26.88},
		["9th"] = {25.39, 26.31, 26.87, 28.19},
		["10th"] = {28.08, 27.33, 28.20, 29.53},
		Gamma = {31.51, 29.64, 30.14, 31.52},
		Azimuth = {32.01, 31.84, 32.29, 32.59},
		Zenith = {35.52, 33.54, 33.59, 34.80},
	},
}

local dan_columns = {jacks = 1, technical = 2, speed = 3, stamina = 4}

---Find the nearest course for the chart's top skillset. Individual skills can dip between dans.
---@param rating number
---@param inputmode string
---@param skillset chart.scoring.Skillset?
---@return string?
function RizuDifficulty.dan(rating, inputmode, skillset)
	local rows = RizuDifficulty.dan_tables[inputmode]
	local column = skillset and dan_columns[skillset]
	if not rows or not column then
		return
	end
	local low, high = -math.huge, math.huge
	---@type string?, string?
	local lower, upper
	for name, row in pairs(rows) do
		local value = row[column]
		if value == rating then
			return name
		elseif value < rating and value > low then
			low, lower = value, name
		elseif value > rating and value < high then
			high, upper = value, name
		end
	end
	if not lower then
		return "Intro"
	elseif not upper then
		return lower .. "+"
	end
	local fraction = (rating - low) / (high - low)
	if fraction < 0.5 then
		return lower .. (fraction > 1 / 6 and "+" or "")
	end
	return upper .. (fraction < 5 / 6 and "-" or "")
end

return RizuDifficulty
