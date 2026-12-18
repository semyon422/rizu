local class = require("class")
local TapLogicNote = require("rizu_mania.logic.notes.TapLogicNote")
local HoldLogicNote = require("rizu_mania.logic.notes.HoldLogicNote")
local SimpleLogicNote = require("rizu_mania.logic.notes.SimpleLogicNote")

---@class rizu_mania.logic.LogicNoteFactory
---@operator call: rizu_mania.logic.LogicNoteFactory
local LogicNoteFactory = class()

---@type {[chart.NoteType]: rizu_mania.logic.notes.LogicNote?}
local notes = {
	tap = TapLogicNote,
	hold = HoldLogicNote,
	laser = HoldLogicNote,
	drumroll = HoldLogicNote,
	mine = SimpleLogicNote,
	shade = SimpleLogicNote,
	fake = SimpleLogicNote,
	sample = SimpleLogicNote,
	sprite = SimpleLogicNote,
}

---@param logic_info rizu_mania.logic.LogicInfo
function LogicNoteFactory:new(logic_info)
	self.logic_info = logic_info
end

---@param note chart.LinkedNote
---@return rizu_mania.logic.notes.LogicNote?
function LogicNoteFactory:getNote(note)
	local Note = notes[note:getType()]
	if not Note then
		return
	end

	return Note(note, self.logic_info)
end

return LogicNoteFactory
