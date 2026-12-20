local class = require("class")

---@alias rizu.LogicNoteState "clear"|"missed"|"passed"

---@class rizu.gamemodes.mania.logic.notes.LogicNote
---@operator call: rizu.gamemodes.mania.logic.notes.LogicNote
---@field previous_in_column rizu.gamemodes.mania.logic.notes.LogicNote?
---@field next_in_column rizu.gamemodes.mania.logic.notes.LogicNote?
---@field pressed_at number?
---@field released_at number?
local LogicNote = class()

LogicNote.index = 0

---@param note chart.LinkedNote
---@param logic_info rizu.gamemodes.mania.logic.LogicInfo
function LogicNote:new(note, logic_info)
	self.linked_note = note
	self.logic_info = logic_info

	self:reset()
end

function LogicNote:reset()
	self.pressed_at = nil
	self.released_at = nil
	self.state = "clear"
end

---@return boolean
function LogicNote:isActive()
	error("not implemented")
end

---@return boolean
function LogicNote:isPlayable()
	return true
end

---@return number?
function LogicNote:getPressedTime()
	return nil
end

---@return boolean
function LogicNote:isEarly()
	return self.logic_info:sub(self:getStartTime()) < 0
end

---@param value any
---@return "retry"?
function LogicNote:input(value)
	error("not implemented")
end

function LogicNote:update()
	error("not implemented")
end

---@return chart.Column
function LogicNote:getColumn()
	return self.linked_note:getColumn()
end

---@return number
function LogicNote:getDeltaTime()
	return self.logic_info:sub(self.linked_note:getStartTime())
end

---@return number
function LogicNote:getStartTime()
	error("not implemented")
end

---@return number
function LogicNote:getEndTime()
	error("not implemented")
end

---@param state string
function LogicNote:switchState(state)
	error("not implemented")
end

---@param a rizu.gamemodes.mania.logic.notes.LogicNote
---@param b rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function LogicNote.__lt(a, b)
	return a.linked_note < b.linked_note
end

return LogicNote
