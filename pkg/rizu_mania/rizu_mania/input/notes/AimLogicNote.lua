local InputNote = require("rizu_mania.input.notes.InputNote")

---@class rizu_mania.input.notes.AimLogicNote: rizu_mania.input.notes.InputNote
---@operator call: rizu_mania.input.notes.AimLogicNote
local AimInputNote = InputNote + {}

AimInputNote.is_bottom = true

return AimInputNote
