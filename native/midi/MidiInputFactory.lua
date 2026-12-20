local class = require("class")
local LuaMidiInput = require("native.midi.LuaMidiInput")
local IMidiInput = require("native.midi.IMidiInput")

---@class native.MidiInputFactory
---@operator call: native.MidiInputFactory
---@field private midiInput native.IMidiInput?
local MidiInputFactory = class()

local function loadMidi()
	if jit.os == "Linux" then
		-- RtMidi can terminate the process on its first port query without an ALSA sequencer.
		local ffi = require("ffi")
		ffi.cdef("int access(const char *pathname, int mode);")
		if ffi.C.access("/dev/snd/seq", 6) ~= 0 then return end
	end
	return require("luamidi")
end

---@return native.IMidiInput
function MidiInputFactory:getMidiInput()
	local midiInput = self.midiInput
	if midiInput then
		return midiInput
	end

	local ok, luamidi = pcall(loadMidi)
	if ok and luamidi then
		midiInput = LuaMidiInput(luamidi)
	else
		midiInput = IMidiInput()
	end

	self.midiInput = midiInput
	return midiInput
end

return MidiInputFactory
