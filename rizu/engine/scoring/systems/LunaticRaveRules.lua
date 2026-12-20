local ReleaseRules = require("rizu.engine.logic.ReleaseRules")

---@class rizu.engine.scoring.systems.LunaticRaveRules : rizu.engine.logic.ReleaseRules
---@operator call: rizu.engine.scoring.systems.LunaticRaveRules
local Rules = ReleaseRules + {}

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function Rules:canPress(note)
	return note:getDeltaTime() > -1
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
---@param value any
---@return "retry"?
function Rules:tapInput(note, value)
	if not value then
		return
	end
	local windows = note.logic_info.timing_values
	local dt = note:getDeltaTime()
	if dt < windows.ShortNote.hit[1] then
		note:switchState("clear")
	elseif dt <= windows.ShortNote.hit[2] then
		note:switchState("passed")
		-- OpenLR2 retries a BAD press on the next note inside the BAD window.
		local next_note = note.next_in_column
		if math.abs(dt) > windows.LongNoteStart.hit[2] and next_note
			and math.abs(next_note:getDeltaTime()) <= windows.ShortNote.hit[2] then
			return "retry"
		end
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function Rules:holdInput(note, value)
	if value and note.state == "clear" and note:getStartResult() == "early" then
		note:switchState("clear")
	else
		ReleaseRules.holdInput(self, note, value)
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function Rules:holdUpdate(note)
	if note.state == "startPassedPressed" and note:getEndDeltaTime() >= 0 then
		note:switchState("endPassed")
	else
		ReleaseRules.holdUpdate(self, note)
	end
end

return Rules()
