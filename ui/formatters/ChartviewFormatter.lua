local class = require("class")
local Color = require("ui.Color")
local Settings = require("rizu.config.Settings")
local dan_list = require("sea.dan.dan_list")

--- Formats info from chartview
--- You can get it from `ui.api.charts:getSelectedChart()`
---@class ui.formatters.ChartviewFormatter
---@overload fun(chartview: rizu.api.Chart?, settings: rizu.config.Config): ui.formatters.ChartviewFormatter
local ChartviewFormatter = class()

---@type {[string]: true}
local dan_chartmeta_keys = {}
for _, dan in pairs(dan_list) do
	for _, cmk in ipairs(dan.chartmeta_keys) do
		dan_chartmeta_keys[cmk.hash .. ":" .. cmk.index] = true
	end
end

local iidx_difficulty_names = {
	B = "Beginner",
	N = "Normal",
	H = "Hyper",
	A = "Another",
	L = "Leggendaria",
}

---@param chartview rizu.api.Chart?
---@param settings rizu.config.Config
function ChartviewFormatter:new(chartview, settings)
	self.chartview = chartview or {}
	self.settings = settings
	self.time_rate = 1
end

---@param chartview rizu.api.Chart?
function ChartviewFormatter:setChartview(chartview)
	self.rate_difficulty = nil
	self.difficulty_pending = false
	self.chartview = chartview or {}
end

---@param time_rate number
---@param rate_difficulty number?
---@param pending boolean?
function ChartviewFormatter:setTimeRate(time_rate, rate_difficulty, pending)
	self.difficulty_pending = pending == true
	if not pending then self.rate_difficulty = rate_difficulty end
	self.time_rate = time_rate
end

---@return {value: string, color: gui.Color}
function ChartviewFormatter:getTimeRate()
	return {
		value = ("%0.02fx"):format(self.time_rate),
		color = Color.rateToColor(self.time_rate, {1, 1, 1, 1})
	}
end

---@param diff_column string? Column to read instead of the selected difficulty calculator setting
---@return {value: string, postfix: string, color: gui.Color}
function ChartviewFormatter:getDifficulty(diff_column)
	local mode = self.chartview.chartmeta_mode
	if mode and mode ~= "mania" then
		return {value = "—", postfix = "EXPERIMENTAL", color = {0.6, 0.8, 1, 1}}
	end
	---@type string
	local column = diff_column or self.settings:getChoice(Settings.keys.select.diff_column)
	local calc = column:match("^(.+)_diff$") or column ---@type string
	local num = self.chartview[column] or self.chartview.difficulty ---@type number?
	if column == "rizu_diff" then
		if self.difficulty_pending then num = self.rate_difficulty
		else num = self.rate_difficulty or num end
	end
	if not num then
		return {value = "—", postfix = calc:upper(), color = {1, 1, 1, 1}}
	end
	if column ~= "rizu_diff" then
		num = num * self.time_rate
	end

	local postfix = calc == "osu" and "★" or calc:upper()

	return {
		value = ("%0.01f"):format(num),
		postfix = postfix,
		color = Color.diffToColor(column, num, {1, 1, 1, 1})
	}
end

---@return string
function ChartviewFormatter:getDuration()
	local duration = (self.chartview.duration or 0) / self.time_rate
	return ("%i:%02i"):format(duration / 60, duration % 60)
end

---@return {value: string, color: gui.Color}
function ChartviewFormatter:getLongNoteRatio()
	local ratio = self.chartview.long_notes_ratio or 0
	return {
		value = ("%i%%"):format(math.floor(ratio * 100 + 0.5)),
		color = Color.lnPercentToColor(ratio, {1, 1, 1, 1})
	}
end

---@return {min: string, max: string, avg: string}
function ChartviewFormatter:getTempo()
	local time_rate = self.time_rate
	return {
		avg = ("%i"):format((self.chartview.tempo or 0) * time_rate), -- SHOULD USE chartview.tempo_avg, but it's always 0
		min = ("%i"):format((self.chartview.tempo_min or 0) * time_rate),
		max = ("%i"):format((self.chartview.tempo_max or 0) * time_rate)
	}
end

---@param bpm number
---@return number bpm at the current time rate
function ChartviewFormatter:scaleBpm(bpm)
	return bpm * self.time_rate
end

---@return string
function ChartviewFormatter:getNoteCount()
	return tostring(self.chartview.notes_count or 0)
end

---@param inputmode string? overrides the chart's own, e.g. the one modifiers produced
---@return string
function ChartviewFormatter:getMode(inputmode)
	local chartview = self.chartview
	local labels = {osu = "AIM", catch = "CATCH", taiko = "TAIKO", sdvx = "SDVX"}
	local label = labels[chartview.chartmeta_mode]
	if label then return label .. " (EXPERIMENTAL)" end
	inputmode = inputmode or chartview.chartdiff_inputmode or chartview.inputmode
	if inputmode and inputmode ~= "" then
		return inputmode:gsub("key", "K"):gsub("scratch", "S"):upper()
	end
	if chartview.mode and chartview.mode ~= "" then
		return chartview.mode:upper()
	end
	return "NO CHART"
end

---@return string
function ChartviewFormatter:getLevel()
	return tostring(self.chartview.level or 0)
end

---@return string
function ChartviewFormatter:getFormat()
	return (self.chartview.format or "unknown"):upper()
end

---@return string?
function ChartviewFormatter:getName()
	local name = self:getBaseName()
	local level = self.chartview.level
	if not name or not level or level <= 0 then
		return name
	end
	return ("[Lv. %i] %s"):format(level, name)
end

---@return string?
function ChartviewFormatter:getBaseName()
	local name = self.chartview.name
	if self.chartview.format ~= "iidx" or not name then
		return name
	end

	local play_style, difficulty = name:match("^(SP)([BNHAL])$")
	if not play_style then
		play_style, difficulty = name:match("^(DP)([BNHAL])$")
	end
	if not play_style then
		return name
	end

	return ("%s %s"):format(iidx_difficulty_names[difficulty], play_style)
end

---@return string
function ChartviewFormatter:getTitle()
	local cv = self.chartview
	return cv.title and not cv.title:match("^%s*$") and cv.title or "Unknown title"
end

---@return string
function ChartviewFormatter:getArtist()
	local cv = self.chartview
	return cv.artist and not cv.artist:match("^%s*$") and cv.artist or "Unknown artist"
end

---@return boolean
function ChartviewFormatter:isRanked()
	return self.chartview.difftable_chartmetas and #self.chartview.difftable_chartmetas > 0 or false
end

---@return boolean
function ChartviewFormatter:isDan()
	local cv = self.chartview
	return cv.hash ~= nil and cv.index ~= nil and dan_chartmeta_keys[cv.hash .. ":" .. cv.index] == true
end

return ChartviewFormatter
