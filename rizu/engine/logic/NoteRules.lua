local class = require("class")

---Shared, stateless transitions. The note owns its state and emits changes for all score systems.
---@class rizu.engine.logic.NoteRules
---@operator call: rizu.engine.logic.NoteRules
local NoteRules = class()

NoteRules.round_to_ms = false

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function NoteRules:canPress(note)
	return true
end

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return integer
function NoteRules:getPriority(note)
	return note.state == "clear" and 0 or -1
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
---@param value any
---@return "retry"?
function NoteRules:tapInput(note, value)
	if not value then
		return
	end
	local result = note:getResult()
	if result == "too early" then
		note:switchState("clear")
	elseif result == "early" or result == "late" then
		note:switchState("missed")
	elseif result == "exactly" then
		note:switchState("passed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
function NoteRules:tapUpdate(note)
	if note:getResult() == "too late" then
		note:switchState("missed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function NoteRules:holdInput(note, value)
	local state = note.state
	if value then
		if state == "clear" then
			local result = note:getStartResult()
			if result == "too early" then
				note:switchState("clear")
			elseif result == "early" or result == "late" then
				note:switchState("startMissedPressed")
			elseif result == "exactly" then
				note:switchState("startPassedPressed")
			end
		elseif state == "startMissed" then
			note:switchState("startMissedPressed")
		end
	elseif state == "startPassedPressed" or state == "startMissedPressed" then
		local result = note:getEndResult()
		if result == "too early" then
			note:switchState("startMissed")
		elseif result == "early" or result == "late" then
			note:switchState("endMissed")
		elseif result == "exactly" then
			note:switchState(state == "startPassedPressed" and "endPassed" or "endMissedPassed")
		end
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function NoteRules:holdUpdate(note)
	if note.state == "clear" and note:getStartResult() == "too late" then
		note:switchState("startMissed")
	end
	if note:isActive() and note:getEndResult() == "too late" then
		note:switchState("endMissed")
	end
end

return NoteRules
