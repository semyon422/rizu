local class = require("class")

---@class rizu.gamemodes.mania.input.notes.InputNote
---@operator call: rizu.gamemodes.mania.input.notes.InputNote
local InputNote = class()

InputNote.is_bottom = false

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@param input_map {[chart.Column]: integer}
function InputNote:new(note, input_map)
	self.logic_note = note
	self.input_map = input_map
end

---@return integer
function InputNote:getPriority()
	return self.logic_note.logic_info.rules:getPriority(self.logic_note)
end

---@param event rizu.VirtualInputEvent
---@return boolean
function InputNote:match(event)
	local note = self.logic_note
	return note:isPlayable() and self.input_map[note:getColumn()] == event.column and note.logic_info.rules:canPress(note)
end

---@param value any
---@return "retry"?
function InputNote:input(value)
	return self.logic_note:input(value)
end

---@return number
function InputNote:getDeltaTime()
	return self.logic_note:getDeltaTime()
end

return InputNote
