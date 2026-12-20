local InputNote = require("rizu.gamemodes.mania.input.notes.InputNote")

---@class rizu.gamemodes.mania.input.notes.CatchInputNote: rizu.gamemodes.mania.input.notes.InputNote
---@operator call: rizu.gamemodes.mania.input.notes.CatchInputNote
local CatchInputNote = InputNote + {}

CatchInputNote.is_bottom = true

---@param value any
function CatchInputNote:input(value)
	if self.logic_note:getDeltaTime() < 0 then
		return
	end
	self.logic_note:input(value)
end

return CatchInputNote
