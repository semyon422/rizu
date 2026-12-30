local IDiffcalc = require("chart.difficulty.IDiffcalc")
local pattern_classifier = require("chart.scoring.pattern_classifier")
local RizuDifficulty = require("rizu.library.RizuDifficulty")

---@class chart.PatternDiffcalc: chart.IDiffcalc
---@operator call: chart.PatternDiffcalc
local PatternDiffcalc = IDiffcalc + {}

PatternDiffcalc.name = "patterns"
PatternDiffcalc.chartdiff_field = "skillset"

-- A section fits a pattern at this label score or above.
local threshold = 0.5
-- A label's hardness is its difficulty times share / (share + this), so a short pattern is not made to look hard.
local share_offset = 0.05
-- A section's difficulty is this percentile of the Rizu curve inside it, to keep spikes.
local SECTION_QUANTILE = 0.9

---The 90th percentile of the Rizu curve inside a section, or 1 without a curve so patterns count equally.
---@param curve {time: number, end_time: number, difficulty: number}[]?
---@param first integer
---@param stop number
---@return number
local function section_difficulty(curve, first, stop)
	if not curve then
		return 1
	end
	local values = {} ---@type number[]
	for i = first, #curve do
		local point = curve[i]
		if point.time >= stop then break end
		table.insert(values, point.difficulty)
	end
	if #values == 0 then
		return 0
	end
	table.sort(values)
	local pos = 1 + (#values - 1) * SECTION_QUANTILE
	local lo = math.floor(pos)
	local hi = math.min(#values, lo + 1)
	return values[lo] + (values[hi] - values[lo]) * (pos - lo)
end

---@param values number[]?
---@return number?
local function median(values)
	if not values or #values == 0 then
		return
	end
	table.sort(values)
	return values[math.ceil(#values / 2)]
end

---@param count {[string]: integer}
---@param difficulty_sum {[string]: number}
---@param bpms {[string]: number[]}
---@param total integer
---@return {[string]: {share: number, difficulty: number, hardness: number, bpm: number?}}
local function finalize(count, difficulty_sum, bpms, total)
	---@type {[string]: {share: number, difficulty: number, hardness: number, bpm: number?}}
	local stats = {}
	for label, c in pairs(count) do
		local share = c / total
		local difficulty = difficulty_sum[label] / c
		stats[label] = {
			share = share,
			difficulty = difficulty,
			hardness = difficulty * share / (share + share_offset),
			bpm = median(bpms[label]),
		}
	end
	return stats
end

---@param sections {time: number}[]
---@param curve {time: number, end_time: number, difficulty: number}[]?
---@param window number
---@return number[]
local function section_difficulties(sections, curve, window)
	local difficulties = {} ---@type number[]
	local first = 1 ---@type integer
	for i, sec in ipairs(sections) do
		while curve and curve[first] and curve[first].end_time <= sec.time do
			first = first + 1
		end
		difficulties[i] = section_difficulty(curve, first, sec.time + window)
	end
	return difficulties
end

---@class chart.PatternDiffcalc.Interval
---@field difficulty number
---@field nps number

---Sections vote for their highest-scoring skillset.
---@param sections chart.scoring.pattern_classifier.SkillSection[]
---@param difficulties number[]
---@param profiles {[string]: chart.PatternDiffcalc.Interval[]}?
---@return {[string]: {share: number, difficulty: number, hardness: number, bpm: number?}}
local function skillset_stats(sections, difficulties, profiles)
	---@type {[string]: integer}, {[string]: number}
	local count, difficulty_sum = {}, {}
	for i, sec in ipairs(sections) do
		local best, value = nil, -math.huge
		for _, label in ipairs(pattern_classifier.SKILLSETS) do
			local score = sec.skillsets[label]
			if score and score > value then
				best, value = label, score
			end
		end
		if best then
			if profiles then
				local interval = {difficulty = difficulties[i], nps = sec.nps}
				profiles[best] = profiles[best] or {}
				table.insert(profiles[best], interval)
				table.insert(profiles.overall, interval)
			end
			count[best] = (count[best] or 0) + 1
			difficulty_sum[best] = (difficulty_sum[best] or 0) + difficulties[i]
		end
	end
	return finalize(count, difficulty_sum, {}, #sections)
end

---The chart's difficulty in each skillset, 0 for absent skillsets.
---@param notes {time: number, column: integer, end_time: number?}[]
---@param inputmode string
---@param difficulty number? Overall Rizu difficulty
---@return {[string]: number}
---@return {[string]: chart.PatternDiffcalc.Interval[]} profiles
---@return number window
function PatternDiffcalc.skillsetDifficulties(notes, inputmode, difficulty)
	if not difficulty or difficulty <= 0 or #notes == 0 then
		return {}, {}, 0
	end
	local sections, window = pattern_classifier.analyzeSkills(notes, inputmode)
	if #sections == 0 then
		return {}, {}, 0
	end
	local profiles = {overall = {}} ---@type {[string]: chart.PatternDiffcalc.Interval[]}
	local curve = RizuDifficulty.rateCurve(notes, inputmode)
	local stats = skillset_stats(sections, section_difficulties(sections, curve, window), profiles)
	-- Curve values are relative within a chart. Anchor the strongest skill to its overall difficulty.
	local peak = 0 ---@type number
	for _, stat in pairs(stats) do
		peak = math.max(peak, stat.hardness)
	end
	local result = {} ---@type {[string]: number}
	for _, label in ipairs(pattern_classifier.SKILLSETS) do
		result[label] = peak > 0 and stats[label] and difficulty * (stats[label].hardness / peak) or 0
	end
	return result, profiles, window
end

---@param sections chart.scoring.pattern_classifier.Section[]
---@param difficulties number[]
---@return {[string]: {share: number, difficulty: number, hardness: number, bpm: number?}}
local function pattern_stats(sections, difficulties)
	---@type {[string]: integer}, {[string]: number}, {[string]: number[]}
	local count, difficulty_sum, bpms = {}, {}, {}
	for i, sec in ipairs(sections) do
		for label, score in pairs(sec.patterns) do
			if score >= threshold then
				count[label] = (count[label] or 0) + 1
				difficulty_sum[label] = (difficulty_sum[label] or 0) + difficulties[i]
				if sec.bpm then
					bpms[label] = bpms[label] or {}
					table.insert(bpms[label], sec.bpm)
				end
			end
		end
	end
	return finalize(count, difficulty_sum, bpms, #sections)
end

---@param stats {[string]: {share: number, difficulty: number, hardness: number, bpm: number?}}
---@return string[]
local function ranked(stats)
	local labels = {} ---@type string[]
	for label in pairs(stats) do
		table.insert(labels, label)
	end
	table.sort(labels, function(a, b)
		if stats[a].hardness ~= stats[b].hardness then
			return stats[a].hardness > stats[b].hardness
		end
		if stats[a].share ~= stats[b].share then
			return stats[a].share > stats[b].share
		end
		return a < b
	end)
	return labels
end

---@param ctx chart.DiffcalcContext
function PatternDiffcalc:compute(ctx)
	local chartdiff = ctx.chartdiff
	-- A recompute must not leave patterns behind from a model the keymode no longer has.
	chartdiff.skillset, chartdiff.pattern_1, chartdiff.pattern_share_1, chartdiff.pattern_bpm_1 = nil, nil, nil, nil
	chartdiff.pattern_2, chartdiff.pattern_share_2, chartdiff.pattern_bpm_2 = nil, nil, nil
	local inputmode = tostring(ctx.chart.inputMode)
	local notes = ctx:getPlaybackNotes()
	local skills, window = pattern_classifier.analyzeSkills(notes, inputmode)
	if #skills == 0 then
		return
	end
	local curve = RizuDifficulty.rateCurve(notes, inputmode)
	chartdiff.skillset = ranked(skillset_stats(skills, section_difficulties(skills, curve, window)))[1]
	local sections = pattern_classifier.analyze(notes, inputmode)
	if not sections then
		return
	end
	local stats = pattern_stats(sections, section_difficulties(sections, curve, pattern_classifier.WINDOW))
	local labels = ranked(stats)
	if labels[1] then
		chartdiff.pattern_1 = labels[1]
		chartdiff.pattern_share_1 = stats[labels[1]].share
		chartdiff.pattern_bpm_1 = stats[labels[1]].bpm
		if labels[2] then
			chartdiff.pattern_2 = labels[2]
			chartdiff.pattern_share_2 = stats[labels[2]].share
			chartdiff.pattern_bpm_2 = stats[labels[2]].bpm
		end
	end
end

return PatternDiffcalc
