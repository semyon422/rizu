local ReleaseRules = require("rizu.engine.logic.ReleaseRules")

---@class rizu.engine.scoring.systems.IidxRules : rizu.engine.logic.ReleaseRules
---@operator call: rizu.engine.scoring.systems.IidxRules
local Rules = ReleaseRules + {}

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function Rules:holdInput(note, value)
	ReleaseRules.holdInput(self, note, value)
	-- A BAD head consumes the charge note without a tail judgement.
	if value and note.state == "startPassedPressed" and math.abs(note:getDeltaTime()) > note.logic_info.timing_values.LongNoteEnd.hit[2] then
		note:switchState("endMissed")
	end
end

return Rules()
