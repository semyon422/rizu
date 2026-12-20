local NativeNoteTypes = require("chart.model.NativeNoteTypes")
local class = require("class")
local table_util = require("table_util")

---@class rizu.ChartAudioSound
---@field time number
---@field name string
---@field volume number?
---@field pan number?

---@class rizu.ChartAudio
---@operator call: rizu.ChartAudio
local ChartAudio = class()

local playable_types = table_util.invert({
	"tap",
	"hold",
})

function ChartAudio:new()
	---@type rizu.ChartAudioSound[]
	self.sounds = {}
	self.keysounds = {} ---@type {[string]: integer}
end

function ChartAudio:sort()
	table.sort(self.sounds, function(a, b)
		if a.time ~= b.time then
			return a.time < b.time
		end
		return a.name < b.name
	end)
end

---@return number
function ChartAudio:getStartTime()
	local sound = self.sounds[1]
	return sound and sound.time or 0
end

---@param chart chart.Chart
---@param with_playable boolean?
---@param checkpoint (fun())?
function ChartAudio:load(chart, with_playable, checkpoint)
	local sounds = self.sounds

	for i, note in chart.notes:iter() do
		if checkpoint and i % 256 == 0 then checkpoint() end
		---@type {sounds: {[1]: string, [2]: number?}[]?}
		local note_data = note.data
		if note_data.sounds and not with_playable and (playable_types[note.type] or NativeNoteTypes[note.type]) then
			for _, sound in ipairs(note_data.sounds) do
				self.keysounds[sound[1]] = (self.keysounds[sound[1]] or 0) + 1
			end
		elseif note_data.sounds then
			for _, sound in ipairs(note_data.sounds) do
				table.insert(sounds, {
					time = note.visualPoint.point.absoluteTime,
					name = sound[1],
					volume = sound[2],
				})
			end
		end
	end

	if checkpoint then checkpoint() end
	self:sort()
end

return ChartAudio
