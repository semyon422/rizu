local class = require("class")
local table_util = require("table_util")
local simplify_notechart = require("chart.transform.simplify_notechart")

---@class chart.DiffcalcContext
---@operator call: chart.DiffcalcContext
local DiffcalcContext = class()

---@param chartdiff sea.Chartdiff
---@param chart chart.Chart
---@param rate number
function DiffcalcContext:new(chartdiff, chart, rate)
	self.chartdiff = chartdiff
	self.chart = chart
	self.rate = rate
end

local note_types = {"tap", "hold", "laser"}

---@return table
function DiffcalcContext:getSimplifiedNotes()
	return table_util.get_or_create(self, "notes", simplify_notechart, self.chart, note_types)
end

---@return table
function DiffcalcContext:getPlaybackNotes()
	if self.rate == 1 then
		return self:getSimplifiedNotes()
	end
	return table_util.get_or_create(self, "playback_notes", simplify_notechart, self.chart, note_types, self.rate)
end

return DiffcalcContext
