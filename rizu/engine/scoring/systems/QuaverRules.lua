local ReleaseRules = require("rizu.engine.logic.ReleaseRules")

---@class rizu.engine.scoring.systems.QuaverRules : rizu.engine.logic.ReleaseRules
---@operator call: rizu.engine.scoring.systems.QuaverRules
local Rules = ReleaseRules + {}

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function Rules:canPress(note)
	return note:getDeltaTime() >= note.logic_info.timing_values.ShortNote.miss[1]
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function Rules:holdUpdate(note)
	-- Quaver awards Good at the end of the extended Okay window.
	if note.state == "startPassedPressed" and note:getEndResult() == "too late" then
		note:switchState("endPassed")
	else
		ReleaseRules.holdUpdate(self, note)
	end
end

return Rules()
