local NoteRules = require("rizu.engine.logic.NoteRules")

---A missed head or an early release ends the hold immediately.
---@class rizu.engine.logic.ReleaseRules : rizu.engine.logic.NoteRules
---@operator call: rizu.engine.logic.ReleaseRules
local ReleaseRules = NoteRules + {}

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function ReleaseRules:holdInput(note, value)
	if value and note.state == "clear" then
		local result = note:getStartResult()
		if result == "exactly" then
			note:switchState("startPassedPressed")
		elseif result == "early" or result == "late" then
			note:switchState("startMissed")
			note:switchState("endMissed")
		end
	elseif not value and note.state == "startPassedPressed" then
		note:switchState(note:getEndResult() == "exactly" and "endPassed" or "endMissed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function ReleaseRules:holdUpdate(note)
	if note.state == "clear" and note:getStartResult() == "too late" then
		note:switchState("startMissed")
		note:switchState("endMissed")
	elseif note.state == "startPassedPressed" and note:getEndResult() == "too late" then
		note:switchState("endMissed")
	end
end

return ReleaseRules
