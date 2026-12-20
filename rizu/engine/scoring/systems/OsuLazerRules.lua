local NoteRules = require("rizu.engine.logic.NoteRules")

---@class rizu.engine.scoring.systems.OsuLazerRules : rizu.engine.logic.NoteRules
---@operator call: rizu.engine.scoring.systems.OsuLazerRules
local Rules = NoteRules + {}

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function Rules:canPress(note)
	local info = note.logic_info
	if note:getDeltaTime() < info.timing_values.ShortNote.miss[1] then
		return false
	end
	local next_note = note.next_in_column
	if next_note and info.time >= next_note.linked_note:getStartTime() then
		return false
	end
	-- A re-grab does not get the tail's 1.5x lenience.
	return info:sub(note.linked_note:getEndTime()) <= info.timing_values.ShortNote.hit[2]
end

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return integer
function Rules:getPriority(note)
	return 0
end

-- OrderedHitPolicy forces earlier, non-overlapping objects to miss on a successful hit.
---@param note rizu.gamemodes.mania.logic.notes.LogicNote
local function missEarlier(note)
	local previous = note.previous_in_column
	while previous and previous:isActive() and previous.linked_note:getEndTime() < note.linked_note:getStartTime() do
		if previous.linked_note:isLong() then
			if previous.state == "clear" then
				previous:switchState("startMissed")
			end
			previous:switchState("endMissed")
		else
			previous:switchState("missed")
		end
		previous = previous.previous_in_column
	end
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
---@param value any
function Rules:tapInput(note, value)
	if value and note:getResult() == "exactly" then
		missEarlier(note)
	end
	NoteRules.tapInput(self, note, value)
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function Rules:holdInput(note, value)
	if value and note.state == "clear" and note:getStartResult() == "exactly" then
		missEarlier(note)
	end
	NoteRules.holdInput(self, note, value)
end

return Rules()
