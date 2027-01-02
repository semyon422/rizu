local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local ChartInfo = require("ui.screens.song_select_v2.ChartInfo")
local Resources = require("ui.Resources")

local test = {}
local lg = love.graphics

---@param value string
---@param color gui.Color
local function newFormatter(value, color)
	return {
		settings = {subscribeChoice = function() end},
		getDifficulty = function() return {value = value, postfix = "RIZU", color = color} end,
		getMode = function() return "4K" end,
		getDuration = function() return "1:00" end,
		getNoteCount = function() return "100" end,
		getTempo = function() return {avg = "120"} end,
		scaleBpm = function(_, bpm) return bpm end,
		getLongNoteRatio = function() return {value = "0%"} end,
	}
end

---@param t testing.T
function test.facts_flow_too(t)
	if not lg.isActive() then assert(love.window.setMode(1000, 720)) end
	Resources.load()
	local info = ChartInfo(FakeGameApi().charts --[[@as rizu.api.Charts]])
	info:setSize(800, ChartInfo.HEIGHT)
	local function cells(notes, duration)
		local formatter = newFormatter("10.0", {1, 1, 1, 1})
		formatter.getNoteCount = function() return notes end
		formatter.getDuration = function() return duration end
		return formatter --[[@as any]]
	end
	info:bind(cells("100", "1:00"))
	info:bind(cells("200", "2:00"))
	local notes, duration = info.cells[3], info.cells[2]
	t:eq(info:getCellText(notes), "00100", "it does not jump")
	info:update(1 / 60)
	local text = info:getCellText(notes)
	t:assert(tonumber(text) > 100 and tonumber(text) < 200 and #text == 5, text)
	t:assert(info:getCellText(duration):match("^01:%d%d$"), info:getCellText(duration))
	t:eq(info:getCellText(info.cells[1]), "4K")
	lg.clear()
	info:draw()
	lg.present()
	for _ = 1, 600 do info:update(1 / 60) end
	t:eq(info:getCellText(notes), "00200")
	t:eq(info:getCellText(duration), "02:00")
	t:eq(info:printTabular("00200"), info:printTabular("11111"), "digits take the same width")
end

---@param t testing.T
function test.number_flows_and_the_skillset_is_an_icon(t)
	if not lg.isActive() then assert(love.window.setMode(1000, 720)) end
	Resources.load()
	local info = ChartInfo(FakeGameApi().charts --[[@as rizu.api.Charts]])
	info:setSize(800, ChartInfo.HEIGHT)
	local patterns = {skillset = "jacks", patterns = {{rank = 1, pattern = "jack", share = 0.5, bpm = 180}}} --[[@as any]]

	info:bind(newFormatter("10.0", {1, 0, 0, 1}) --[[@as any]], patterns)
	t:eq(info.shown_value, 10, "the first number is shown at once")
	t:eq(info.skillset, "jacks")
	t:assert(rawget(Resources.sprites, "skillset_jacks"), "the skillset icon exists")

	info:bind(newFormatter("30.0", {0, 0, 1, 1}) --[[@as any]], patterns)
	t:eq(info.shown_value, 10, "it does not jump")
	info:update(1 / 60)
	t:assert(info.shown_value > 10 and info.shown_value < 30, "on its way")
	t:assert(info.shown_color[1] < 1 and info.shown_color[3] > 0, "the color flows too")
	local value, red = info.shown_value, info.shown_color[1]
	local formatter = assert(info.cvf)
	formatter.difficulty_pending = true
	info:update(1)
	t:eq(info.shown_value, value)
	t:eq(info.shown_color[1], red)
	formatter.difficulty_pending = false
	lg.clear()
	info:draw()
	lg.present()
	for _ = 1, 600 do info:update(1 / 60) end
	t:eq(info.shown_value, 30)
	t:tdeq({info.shown_color[1], info.shown_color[3]}, {0, 1})

	t:eq(info.skillset, "jacks")

	info:bind(newFormatter("—", {1, 1, 1, 1}) --[[@as any]])
	t:eq(info.skillset, nil, "no patterns, no skillset")
	t:eq(info.shown_value, nil, "text is shown at once")
	lg.clear()
	info:draw()
	lg.present()
end

---@param t testing.T
function test.wait_for_selected_chart_difficulty(t)
	if not lg.isActive() then assert(love.window.setMode(1000, 720)) end
	Resources.load()
	local charts = FakeGameApi().charts
	function charts:estimateDan(rating, mode, skillset)
		t:eq(mode, "4key")
		t:eq(skillset, "jacks")
		return rating == 28 and "Beta+" or "Alpha-"
	end
	local info = ChartInfo(charts --[[@as rizu.api.Charts]])
	local patterns = {skillset = "jacks", dan = "10th", patterns = {}} --[[@as any]]
	local function chart(index)
		local row = charts.sets[index][1]
		row.chartdiff_inputmode = "4key"
		return row
	end
	local formatter = require("ui.formatters.ChartviewFormatter")(chart(1), {
		getChoice = function() return "rizu_diff" end,
		subscribeChoice = function() end,
	} --[[@as any]])
	formatter:setTimeRate(1.2, 28)
	info:bind(formatter, patterns)
	local red = info.shown_color[1]
	for i = 2, 3 do
		formatter:setChartview(chart(i))
		formatter:setTimeRate(1.2, nil, true)
		info:bind(formatter, patterns)
		info:update(1)
		t:eq(info.dan_icon, Resources.sprites.dan_4k_reform_beta)
		t:eq(info.dan_sign, Resources.sprites.dan_plus)
		t:eq(info.shown_value, 28)
		t:eq(info.shown_color[1], red)
	end
	formatter:setTimeRate(1.2, 21)
	info:bind(formatter, patterns)
	info:update(1)
	t:eq(info.shown_value, 21)
	t:eq(info.dan_icon, Resources.sprites.dan_4k_reform_alpha)
	t:eq(info.dan_sign, Resources.sprites.dan_minus)
	formatter:setTimeRate(1.3, nil, true)
	info:bind(formatter, patterns)
	t:eq(info.dan_sign, Resources.sprites.dan_minus)
	formatter:setTimeRate(1.3, 28)
	info:bind(formatter, patterns)
	t:eq(info.dan_sign, Resources.sprites.dan_plus)
	t:eq(patterns.dan, "10th")
end

---@param t testing.T
function test.dan_only_on_4k(t)
	if not lg.isActive() then assert(love.window.setMode(1000, 720)) end
	Resources.load()
	local info = ChartInfo(FakeGameApi().charts --[[@as rizu.api.Charts]])
	info:setSize(1000, ChartInfo.HEIGHT)
	local formatter = newFormatter("26.8", {1, 1, 1, 1}) --[[@as any]]
	local patterns = {skillset = "jacks", dan = "10th+", patterns = {}} --[[@as any]]
	info:bind(formatter, patterns)
	t:eq(info.dan_icon, Resources.sprites.dan_4k_reform_10)
	t:eq(info.dan_sign, Resources.sprites.dan_plus)
	info:draw()

	patterns.dan = "Alpha-"
	info:bind(formatter, patterns)
	t:eq(info.dan_icon, Resources.sprites.dan_4k_reform_alpha)
	t:eq(info.dan_sign, Resources.sprites.dan_minus)

	formatter.getMode = function() return "7K" end
	info:bind(formatter, patterns)
	t:eq(info.dan_icon, nil)
	t:eq(info.dan_sign, nil)
end

return test
