local NoteRules = require("rizu.engine.logic.NoteRules")

---@class rizu.engine.scoring.systems.OsuManiaV1Rules : rizu.engine.logic.NoteRules
---@operator call: rizu.engine.scoring.systems.OsuManiaV1Rules
local Rules = NoteRules + {}

local epsilon = 1e-9

---@param note rizu_mania.logic.notes.LogicNote
---@return integer
function Rules:getPriority(note)
	-- A broken hold can be picked back up before the next note in its column.
	if note.state == "startMissed" then
		return 0
	end
	return NoteRules.getPriority(self, note)
end

---@param note rizu_mania.logic.notes.TapLogicNote
function Rules:tapUpdate(note)
	if note:getDeltaTime() >= note.logic_info.timing_values.ShortNote.hit[2] - epsilon then
		note:switchState("missed")
	end
end

---@param note rizu_mania.logic.notes.HoldLogicNote
---@param value any
function Rules:holdInput(note, value)
	-- Stable checks the timeout before reading the key, even on a release frame.
	local windows = note.logic_info.timing_values
	local tail = note:getEndDeltaTime()
	if tail >= windows.LongNoteEnd.hit[2] - epsilon then
		return
	end
	if value and note.state == "clear" then
		local head = note:getDeltaTime()
		if head < windows.LongNoteStart.miss[1] - epsilon then
			note:switchState("clear")
		elseif head < windows.LongNoteStart.hit[1] - epsilon then
			note:switchState("startMissedPressed")
		elseif head <= windows.LongNoteStart.hit[2] + epsilon then
			note:switchState("startPassedPressed")
		end
	elseif value and note.state == "startMissed" then
		note:switchState("startMissedPressed")
	elseif not value and note.pressed_at then
		if tail < windows.LongNoteEnd.hit[1] - epsilon then
			note:switchState("startMissed")
		else
			note:switchState(note.state == "startPassedPressed" and "endPassed" or "endMissedPassed")
		end
	end
end

---@param note rizu_mania.logic.notes.HoldLogicNote
function Rules:holdUpdate(note)
	local windows = note.logic_info.timing_values
	if note.state == "clear" and note:getDeltaTime() > windows.LongNoteStart.hit[2] + epsilon then
		note:switchState("startMissed")
	end

	local tail = windows.LongNoteEnd
	local dt = note:getEndDeltaTime()
	if note.pressed_at then
		if dt >= tail.miss[2] - epsilon then
			note:switchState(note.state == "startPassedPressed" and "endPassed" or "endMissedPassed")
		end
	elseif note.state == "startMissed" and dt >= tail.hit[2] - epsilon then
		note:switchState("endMissed", tail.hit[2])
	end
end

return Rules()
