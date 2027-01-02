local Difficulty = require("rizu.library.RizuDifficulty")
local Pattern = require("chart.difficulty.PatternDiffcalc")
local classifier = require("chart.scoring.pattern_classifier")
local fatigue = require("rizu.ai_player.Fatigue")

---@alias rizu.ai_player.Note {time: number, column: integer, end_time: number?}

-- Match the six decimal places used by the training reader before threshold comparisons.
---@param v number
---@return number
local function six(v)
	return assert(tonumber(("%.6f"):format(v)))
end

---@param notes rizu.ai_player.Note[]
---@param mode string
---@param diff number
---@return number mean
---@return number sd
---@return number median
---@return number[] skills
---@return number rice
local function profile(notes, mode, diff)
	local skills = Pattern.skillsetDifficulties(notes, mode, diff)
	local sections = classifier.analyzeSkills(notes, mode)
	local curve, rice = Difficulty.rateCurve(notes, mode)
	assert(curve and rice, "difficulty curve unavailable")
	local k, j, sum, sq = 1, 1, 0, 0 ---@type integer, integer, number, number
	local strain, counts = {}, {} ---@type number[], {[string]: integer}
	for i, note in ipairs(notes) do
		while curve[k + 1] and curve[k + 1].time <= note.time do k = k + 1 end
		while sections[j + 1] and sections[j + 1].time <= note.time do j = j + 1 end
		local d = curve[k].difficulty
		strain[i] = d
		sum, sq = sum + d, sq + d * d
		if sections[j] then
			local scores, best = sections[j].skillsets, classifier.SKILLSETS[1]
			for _, label in ipairs(classifier.SKILLSETS) do
				if scores[label] > scores[best] then best = label end
			end
			counts[best] = (counts[best] or 0) + 1
		end
	end
	table.sort(strain)
	local n, values = #notes, {} ---@type integer, number[]
	for _, label in ipairs({"jacks", "technical", "speed", "stamina"}) do
		table.insert(values, six(skills[label] or 0))
		table.insert(values, six((counts[label] or 0) / n))
	end
	local mean = sum / n
	return six(mean), six(math.sqrt(math.max(0, sq / n - mean * mean))), six(strain[math.ceil(n / 2)]), values, rice
end

---@param a number[]
---@param x number
---@param inclusive boolean?
---@return integer
local function count_before(a, x, inclusive)
	local l, r = 0, #a + 1
	while l + 1 < r do
		local m = math.floor((l + r) / 2)
		if a[m] < x or inclusive and a[m] == x then l = m else r = m end
	end
	return l
end

---@param times number[]
---@param window number
---@return number
local function sustain(times, window)
	local a, b, sum = 1, 1, 0 ---@type integer, integer, integer
	for _, t in ipairs(times) do
		while times[a] and times[a] < t - window / 2 do a = a + 1 end
		while times[b] and times[b] < t + window / 2 do b = b + 1 end
		sum = sum + (b - a)
	end
	return sum / (#times * window)
end

---@param x number
---@return boolean
local function finite(x)
	return type(x) == "number" and x > -math.huge and x < math.huge
end

---@param notes rizu.ai_player.Note[]
---@param mode string
---@param diff number?
---@return number[] features
local function features(notes, mode, diff)
	local n = #notes
	assert(n > 0, "empty chart")
	local times, ends, columns, sizes = {}, {}, {}, {} ---@type number[], number[], integer[], {[number]: integer}
	local layout = assert(Difficulty.layouts[mode])
	local groups = {} ---@type integer[]
	local heads, tails = {}, {} ---@type number[][], number[][]
	for c = 1, #(layout.columns or layout.groups) do
		groups[c] = layout.groups[layout.columns and layout.columns[c][1] or c]
		heads[c], tails[c] = {}, {}
	end
	local first = notes[1].time
	local last_end, holds = first, 0 ---@type number, integer
	for i, note in ipairs(notes) do
		local t, e, c = note.time, note.end_time or note.time, note.column
		assert(finite(t) and finite(e) and e >= t and groups[c]
			and (i == 1 or t >= notes[i - 1].time), "invalid notes")
		assert(e - first <= 3600, "chart too long")
		t, e = six(t), six(e)
		times[i], ends[i], columns[i] = t, e, c
		last_end = math.max(last_end, e)
		sizes[t] = (sizes[t] or 0) + 1
		if e > t then holds = holds + 1 end
		if e - t > .04 then
			table.insert(heads[c], t)
			table.insert(tails[c], e)
		end
	end
	for _, a in ipairs(tails) do table.sort(a) end
	diff = diff or assert(Difficulty.rate(notes, mode))
	local mean, sd, median, skills, rice = profile(notes, mode, diff)
	diff, rice = six(diff), six(rice)
	local duration = math.max(1, last_end - times[1])
	local last_lane, previous, occupied, chords = {}, {}, {}, {} ---@type integer[], number[], boolean[], integer[]
	local jack, repress, overlap, jack_chord, jack_speed = 0, 0, 0, 0, 0 ---@type integer, integer, integer, integer, number
	local gap_sum, gap_sq, gaps = 0, 0, 0 ---@type number, number, integer
	for i, t in ipairs(times) do
		local c, last = columns[i], last_lane[columns[i]]
		local delta = last and t - times[last] or math.huge
		previous[i], chords[i] = delta, sizes[t]
		if delta < .15 then
			jack = jack + 1
			if chords[i] > 1 then jack_chord = jack_chord + 1 end
		end
		if delta < .25 then jack_speed = jack_speed + 1 / math.max(delta, .04) end
		if last and ends[last] > times[last] and t - ends[last] < .1 then repress = repress + 1 end
		last_lane[c] = i
		if i > 1 and t ~= times[i - 1] then
			local g = math.min(t - times[i - 1], .4)
			gap_sum, gap_sq, gaps = gap_sum + g, gap_sq + g * g, gaps + 1
		end
		local concurrent = 0 ---@type integer
		occupied[i] = false
		for key = 1, #groups do
			local active = count_before(heads[key], t - .02) - count_before(tails[key], t + .02, true)
			concurrent = concurrent + active
			if key ~= c and groups[key] == groups[c] and active > 0 then occupied[i] = true end
		end
		if concurrent >= 2 then overlap = overlap + 1 end
	end
	local irregular = gaps == 0 and 0 or math.sqrt(math.max(0, gap_sq / gaps - (gap_sum / gaps) ^ 2))
	local small = {rice, math.log(duration), holds / n, n / duration, jack / n, irregular, repress / n, overlap / n,
		mean, sd, median, sustain(times, 10), sustain(times, 30), jack_chord / n, jack_speed / n}
	for _, s in ipairs(skills) do table.insert(small, s) end
	local x = {diff, math.max(diff - 24, 0), math.max(diff - 28, 0), math.max(diff - 32, 0)}
	for _, v in ipairs(small) do table.insert(x, v) end
	for _, v in ipairs(small) do table.insert(x, v * (diff - 30) / 5) end
	local hand, wrist, shares = fatigue(times, ends, columns, groups, previous, chords, occupied, n + holds)
	table.insert(x, hand)
	table.insert(x, wrist)
	table.insert(x, shares[1])
	table.insert(x, shares[2])
	return x
end

return features
