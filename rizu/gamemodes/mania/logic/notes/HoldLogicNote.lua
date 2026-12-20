local table_util = require("table_util")
local LogicNote = require("rizu.gamemodes.mania.logic.notes.LogicNote")

---@alias rizu.HoldLogicNoteState
---| "clear"
---| "startMissed"
---| "endMissed"
---| "startMissedPressed"
---| "startPassedPressed"
---| "endPassed"
---| "endMissedPassed"

---@type {[rizu.HoldLogicNoteState]: integer}
local active_states = table_util.invert({
	"clear",
	"startMissed",
	"startMissedPressed",
	"startPassedPressed",
})

---@class rizu.gamemodes.mania.logic.notes.HoldLogicNote: rizu.gamemodes.mania.logic.notes.LogicNote
---@operator call: rizu.gamemodes.mania.logic.notes.HoldLogicNote
local HoldLogicNote = LogicNote + {}

---@param note chart.LinkedNote
---@param logic_info rizu.gamemodes.mania.logic.LogicInfo
function HoldLogicNote:new(note, logic_info)
	assert(note:isLong())

	LogicNote.new(self, note, logic_info)
end

---@return boolean
function HoldLogicNote:isActive()
	return not not active_states[self.state]
end

---@param value any
function HoldLogicNote:input(value)
	self.logic_info.rules:holdInput(self, value)
end

function HoldLogicNote:update()
	self.logic_info.rules:holdUpdate(self)
end

---@return number
function HoldLogicNote:getEndDeltaTime()
	return self.logic_info:sub(self.linked_note:getEndTime())
end

---@return number
function HoldLogicNote:getStartTime()
	return self.linked_note:getStartTime() + self.logic_info:getNoteMinTime("LongNoteStart")
end

---@return number
function HoldLogicNote:getEndTime()
	return self.linked_note:getEndTime() + self.logic_info:getNoteMaxTime("LongNoteEnd")
end

---@return number
function HoldLogicNote:getHeadEndTime()
	return self.linked_note:getStartTime() + self.logic_info:getNoteMaxTime("LongNoteStart")
end

---@return number?
function HoldLogicNote:getPressedTime()
	return self.pressed_at
end

---@return sea.TimingResult
function HoldLogicNote:getStartResult()
	local dt = self:getDeltaTime()
	return self.logic_info.timing_values:hit("LongNoteStart", dt)
end

---@return sea.TimingResult
function HoldLogicNote:getEndResult()
	local dt = self:getEndDeltaTime()
	return self.logic_info.timing_values:hit("LongNoteEnd", dt)
end

---@param state rizu.HoldLogicNoteState
---@param deadline number?
function HoldLogicNote:switchState(state, deadline)
	local old_state = self.state
	self.state = state

	local start_last_time = self.logic_info.timing_values:getMaxTime("LongNoteStart")
	local end_last_time = deadline or self.logic_info.timing_values:getMaxTime("LongNoteEnd")

	local delta_time = 0
	local current_time = 0
	if old_state == "clear" then
		current_time = math.min(self.logic_info:getTime(), self:getHeadEndTime())
		delta_time = math.min(self:getDeltaTime(), start_last_time)
	else
		current_time = math.min(self.logic_info:getTime(), self.linked_note:getEndTime() + end_last_time * self.logic_info.rate)
		delta_time = math.min(self:getEndDeltaTime(), end_last_time)
	end

	local press_delta_time ---@type number?
	if state == "startPassedPressed" or state == "startMissedPressed" then
		press_delta_time = self.logic_info:sub(self.linked_note:getStartTime())
	end

	self.logic_info:addNoteChange({
		index = self.index,
		column = self:getColumn(),
		type = "hold",
		time = current_time,
		delta_time = delta_time,
		press_delta_time = press_delta_time,
		hold_end_time = press_delta_time and self.linked_note:getEndTime(),
		hold_start_time = press_delta_time and self.linked_note:getStartTime(),
		hold_rate = press_delta_time and self.logic_info.rate ~= 1 and self.logic_info.rate or nil,
		old_state = old_state,
		new_state = state,
	})

	if not self.pressed_at and (state == "startPassedPressed" or state == "startMissedPressed") then
		self.pressed_at = current_time
	end
	if self.pressed_at and state ~= "startPassedPressed" and state ~= "startMissedPressed" then
		self.pressed_at = nil
	end
end

HoldLogicNote.__lt = LogicNote.__lt

return HoldLogicNote
