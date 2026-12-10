local DifficultyModel = require("chart.difficulty.DifficultyModel")
local DiffcalcContext = require("chart.difficulty.DiffcalcContext")
local PatternDiffcalc = require("chart.difficulty.PatternDiffcalc")
local pattern_classifier = require("chart.scoring.pattern_classifier")
local Pattern = require("chart.scoring.Pattern")
local TestChartFactory = require("sea.chart.TestChartFactory")

local test = {}

-- Rows on a 1/4 grid at a BPM for 12 s, columns from a list of rows repeated in order.
---@param bpm number
---@param pattern integer[][]
---@return table[]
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

---@param t testing.T
function test.classifies_patterns(t)
	local source = TestChartFactory():create("4key", chart(180, {{1}, {3}, {2}, {4}}))
	local chartdiff = source.chartdiff
	DifficultyModel():compute(chartdiff, source.chart, 1)

	t:assert(chartdiff.skillset == "speed" or chartdiff.skillset == "stamina"
		or chartdiff.skillset == "jacks" or chartdiff.skillset == "technical", chartdiff.skillset)
	t:assert(chartdiff.pattern_1, "a pattern")
	t:assert(chartdiff.pattern_1 ~= "speed" and chartdiff.pattern_1 ~= "stamina"
		and chartdiff.pattern_1 ~= "jacks" and chartdiff.pattern_1 ~= "technical", chartdiff.pattern_1)
	t:assert(chartdiff.pattern_share_1 and chartdiff.pattern_share_1 > 0 and chartdiff.pattern_share_1 <= 1, chartdiff.pattern_share_1)
	t:assert(math.abs(chartdiff.pattern_bpm_1 - 180) < 0.01, chartdiff.pattern_bpm_1)
end

---@param t testing.T
function test.skillset_without_patterns_for_a_skillset_only_model(t)
	-- The 14K model labels only skillsets: the skillset is stored, pattern columns stay nil.
	local source = TestChartFactory():create("14key2scratch",
		chart(180, {{1}, {3}, {5}, {7}, {9}, {11}, {13}, {14}, {2}, {4}, {6}, {8}, {10}, {12}}))
	local chartdiff = source.chartdiff
	PatternDiffcalc:compute(DiffcalcContext(chartdiff, source.chart, 1))

	t:assert(chartdiff.skillset == "speed" or chartdiff.skillset == "stamina"
		or chartdiff.skillset == "jacks" or chartdiff.skillset == "technical", chartdiff.skillset)
	t:eq(chartdiff.pattern_1, nil)
	t:eq(chartdiff.pattern_share_1, nil)
	t:eq(chartdiff.pattern_bpm_1, nil)
	t:eq(chartdiff.pattern_2, nil)
end

---@param t testing.T
function test.skillset_difficulties(t)
	local difficulties = PatternDiffcalc.skillsetDifficulties(chart(180, {{1}, {3}, {2}, {4}}), "4key")
	for _, name in ipairs(pattern_classifier.SKILLSETS) do
		t:assert(difficulties[name] and difficulties[name] >= 0, name)
	end
	-- 5K borrows the 7K model, so it has them too; 3K has no model to borrow.
	local borrowed = PatternDiffcalc.skillsetDifficulties(chart(180, {{1}, {3}, {2}, {4}, {5}}), "5key")
	for _, name in ipairs(pattern_classifier.SKILLSETS) do
		t:assert(borrowed[name] and borrowed[name] >= 0, "5key " .. name)
	end
	t:tdeq(PatternDiffcalc.skillsetDifficulties(chart(180, {{1}, {3}, {2}}), "3key"), {})
end

---@param t testing.T
function test.no_patterns_for_keymodes_without_a_model(t)
	local source = TestChartFactory():create("3key", chart(180, {{1}, {3}, {2}}))
	local chartdiff = source.chartdiff
	DifficultyModel():compute(chartdiff, source.chart, 1)
	t:eq(chartdiff.skillset, nil)
end

---@param t testing.T
function test.clears_stale_patterns_without_a_model(t)
	local source = TestChartFactory():create("3key", chart(180, {{1}, {3}, {2}}))
	local chartdiff = source.chartdiff
	chartdiff.skillset, chartdiff.pattern_1, chartdiff.pattern_share_1, chartdiff.pattern_bpm_1 = "speed", "stream", 0.5, 180
	chartdiff.pattern_2, chartdiff.pattern_share_2, chartdiff.pattern_bpm_2 = "jackhammer", 0.2, 150
	PatternDiffcalc:compute(DiffcalcContext(chartdiff, source.chart, 1))

	t:eq(chartdiff.skillset, nil)
	t:eq(chartdiff.pattern_1, nil)
	t:eq(chartdiff.pattern_share_1, nil)
	t:eq(chartdiff.pattern_bpm_1, nil)
	t:eq(chartdiff.pattern_2, nil)
	t:eq(chartdiff.pattern_share_2, nil)
	t:eq(chartdiff.pattern_bpm_2, nil)
end

---@param t testing.T
function test.no_patterns_for_a_bogus_span(t)
	local source = TestChartFactory():create("4key", {
		{time = -2147483.648, column = 1},
		{time = 23, column = 2},
	})
	local chartdiff = source.chartdiff
	PatternDiffcalc:compute(DiffcalcContext(chartdiff, source.chart, 1))

	t:eq(chartdiff.skillset, nil)
	t:eq(chartdiff.pattern_1, nil)
	t:eq(chartdiff.pattern_bpm_1, nil)
end

---@param t testing.T
function test.every_model_label_has_a_pattern_id(t)
	local is_skillset = {} ---@type {[string]: true}
	for _, label in ipairs(pattern_classifier.SKILLSETS) do
		is_skillset[label] = true
	end
	for _, name in ipairs({"chart.scoring.pattern_classifier_4k", "chart.scoring.pattern_classifier_7k"}) do
		local model = require(name) --[[@as chart.scoring.pattern_classifier.Model]]
		for _, label in ipairs(model.labels) do
			if not is_skillset[label] then
				t:ne(Pattern:encode_safe(label), nil, name .. " labels " .. label)
			end
		end
	end
end

return test
