local NoteRules = require("rizu.engine.logic.NoteRules")

---@class rizu.engine.scoring.systems.OsuManiaV1Rules : rizu.engine.logic.NoteRules
---@operator call: rizu.engine.scoring.systems.OsuManiaV1Rules
local Rules = NoteRules + {}

Rules.round_to_ms = true

local epsilon = 1e-9

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function Rules:canPress(note)
	-- Stable locks the entire column until an early judgement reaches its start time.
	local previous = note.previous_in_column ---@type rizu.gamemodes.mania.logic.notes.LogicNote?
	local time = note.logic_info:getTime()
	while previous and previous.linked_note:getStartTime() > time do
		if not previous:isActive() then
			return false
		end
		previous = previous.previous_in_column
	end
	return true
end

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return integer
function Rules:getPriority(note)
	-- A broken hold can be picked back up before the next note in its column.
	if note.state == "startMissed" then
		return 0
	end
	return NoteRules.getPriority(self, note)
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
function Rules:tapUpdate(note)
	if note:getDeltaTime() >= note.logic_info.timing_values.ShortNote.hit[2] - epsilon then
		note:switchState("missed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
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
		note.released_at = nil
		note:switchState("startMissedPressed")
	elseif not value and note.pressed_at then
		if tail < windows.LongNoteEnd.hit[1] - epsilon then
			note.released_at = note.logic_info:getTime()
			note:switchState("startMissed")
		else
			note:switchState(note.state == "startPassedPressed" and "endPassed" or "endMissedPassed")
		end
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function Rules:holdUpdate(note)
	local windows = note.logic_info.timing_values
	local tail = windows.LongNoteEnd
	local dt = note:getEndDeltaTime()
	if note.pressed_at then
		if dt >= tail.miss[2] - epsilon then
			note:switchState(note.state == "startPassedPressed" and "endPassed" or "endMissedPassed")
		end
		return
	end

	local deadline = tail.hit[1] ---@type number
	if note.state == "clear" then
		local head = windows.LongNoteStart.hit[2]
		if note:getDeltaTime() <= head + epsilon then
			return
		end
		note:switchState("startMissed")
		local duration = note.linked_note:getEndTime() - note.linked_note:getStartTime()
		deadline = math.max(deadline, head - duration / note.logic_info.rate)
	elseif note.released_at and note.released_at > note:getHeadEndTime() + epsilon then
		-- Stable skips unpressed checks after a late break until the tail timeout.
		deadline = tail.hit[2]
	end
	if dt >= deadline - epsilon then
		note:switchState("endMissed", deadline)
	end
end

return Rules()
