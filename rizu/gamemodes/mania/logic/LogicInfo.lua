local class = require("class")
local TimingValues = require("sea.chart.TimingValues")

---@class rizu.LogicNoteChange
---@field index integer
---@field column chart.Column
---@field type "tap"|"hold"
---@field time number
---@field delta_time number
---@field hold_end_time number? Chart time of the tail on a press.
---@field hold_start_time number? Chart time of the head on a press.
---@field hold_rate number? Playback rate on a hold press, omitted at 1x.
---@field press_delta_time number? -- head/re-press offset for a hold press
---@field old_state string
---@field new_state string

---@class rizu.gamemodes.mania.logic.LogicInfo
---@operator call: rizu.gamemodes.mania.logic.LogicInfo
---@field time number
---@field rate number
---@field timing_values sea.TimingValues
---@field note_changes rizu.LogicNoteChange[]
---@field on_note_change fun(change: rizu.LogicNoteChange)?
local LogicInfo = class()

LogicInfo.rules = require("rizu.engine.logic.NoteRules")()

function LogicInfo:new()
	self.time = 0
	self.rate = 1
	self.timing_values = TimingValues()
	self.note_changes = {}
end

---@return number
function LogicInfo:getTime()
	if self.rules.round_to_ms then
		return math.floor(self.time * 1000 + 0.5) / 1000
	end
	return self.time
end

---@param time number
---@return number
function LogicInfo:sub(time)
	local dt = (self:getTime() - time) / self.rate
	if self.rules == LogicInfo.rules then
		return dt
	end
	-- Keep exact millisecond boundaries inclusive after subtracting floating-point chart times.
	return math.floor(dt * 1e9 + 0.5) / 1e9
end

---@param key sea.TimingObjectKey
---@return number
function LogicInfo:getNoteMinTime(key)
	return self.timing_values:getMinTime(key) * self.rate
end

---@param key sea.TimingObjectKey
---@return number
function LogicInfo:getNoteMaxTime(key)
	return self.timing_values:getMaxTime(key) * self.rate
end

---@param change rizu.LogicNoteChange
function LogicInfo:addNoteChange(change)
	table.insert(self.note_changes, change)
	if self.on_note_change then
		self.on_note_change(change)
	end
end

return LogicInfo
