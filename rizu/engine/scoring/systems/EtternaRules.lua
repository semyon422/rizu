local NoteRules = require("rizu.engine.logic.NoteRules")

---@class rizu.engine.scoring.systems.EtternaRules : rizu.engine.logic.NoteRules
---@operator call: rizu.engine.scoring.systems.EtternaRules
local Rules = NoteRules + {}

local epsilon = 1e-9

---@param note rizu.gamemodes.mania.logic.notes.LogicNote
---@return boolean
function Rules:canPress(note)
	if note.state ~= "clear" then
		return note.state == "startPassedPressed"
	end
	local window = note.logic_info.timing_values.ShortNote.hit[2]
	return math.abs(note:getDeltaTime()) <= window + epsilon
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
---@param value any
function Rules:tapInput(note, value)
	if value and self:canPress(note) then
		note:switchState("passed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.TapLogicNote
function Rules:tapUpdate(note)
	if note:getDeltaTime() > note.logic_info.timing_values.ShortNote.hit[2] + epsilon then
		note:switchState("missed")
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
---@param value any
function Rules:holdInput(note, value)
	if note.state == "clear" then
		if value and self:canPress(note) then
			note:switchState("startPassedPressed")
		end
	elseif note.state == "startPassedPressed" then
		if value then
			note.released_at = nil
		else
			note.released_at = math.max(note.logic_info.time, note.linked_note:getStartTime())
		end
	end
end

---@param note rizu.gamemodes.mania.logic.notes.HoldLogicNote
function Rules:holdUpdate(note)
	local info = note.logic_info
	local windows = info.timing_values
	if note.state == "clear" and note:getDeltaTime() > windows.LongNoteStart.hit[2] + epsilon then
		note:switchState("startMissed")
	end
	if note.state == "startMissed" then
		if note:getEndDeltaTime() >= 0 then
			note:switchState("endMissed")
		end
	elseif note.state == "startPassedPressed" then
		-- Etterna restores hold life on a re-press and never judges the release offset.
		if note.released_at then
			local drop = note.released_at - windows.LongNoteEnd.hit[1] * info.rate
			if drop < note.linked_note:getEndTime() and info.time >= drop then
				note:switchState("endMissed", (drop - note.linked_note:getEndTime()) / info.rate)
				return
			end
		end
		if note:getEndDeltaTime() >= 0 then
			note:switchState("endPassed")
		end
	end
end

return Rules()
