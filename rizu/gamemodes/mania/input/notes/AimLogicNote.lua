local InputNote = require("rizu.gamemodes.mania.input.notes.InputNote")

---@class rizu.gamemodes.mania.input.notes.AimLogicNote: rizu.gamemodes.mania.input.notes.InputNote
---@operator call: rizu.gamemodes.mania.input.notes.AimLogicNote
local AimInputNote = InputNote + {}

AimInputNote.is_bottom = true

return AimInputNote
