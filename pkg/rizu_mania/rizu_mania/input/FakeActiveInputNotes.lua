local class = require("class")

---@class rizu_mania.input.FakeActiveInputNotes
---@operator call: rizu_mania.input.FakeActiveInputNotes
local FakeActiveInputNotes = class()

---@param input_notes rizu_mania.input.notes.InputNote[]
function FakeActiveInputNotes:new(input_notes)
	self.input_notes = input_notes
end

function FakeActiveInputNotes:getNotes()
	return self.input_notes
end

return FakeActiveInputNotes
