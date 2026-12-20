local class = require("class")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")
local Knob = require("rizu.gamemodes.sdvx.Knob")

---@class rizu.gamemodes.sdvx.Input
---@operator call: rizu.gamemodes.sdvx.Input
---@field knobs rizu.gamemodes.sdvx.Knob[]
local Input = class()
---@type {[string]: integer}
Input.bindings = {a = 1, s = 2, l = 3, [";"] = 4, lalt = 5, ralt = 6, q = 7, w = 8, p = 9, ["["] = 10}

---@param bindings table?
function Input:new(bindings)
	self.bindings = bindings or Input.bindings
	self.knobs = {Knob(1, false, 0), Knob(1, false, 0)}
end

---@param event {name: string, [integer]: any}
---@return rizu.VirtualInputEvent?
function Input:transform(event)
	if event.name ~= "keypressed" and event.name ~= "keyreleased" then return end
	local id = self.bindings[event[2] or event[1]] -- Prefer scancode when provided by LÖVE.
	if not id then return end
	return VirtualInputEvent(id, event.name == "keypressed", 1)
end

-- Called by a configured hardware adapter, not by polling arbitrary joystick axes.
---@param lane integer
---@param value number
---@param paused boolean?
---@return rizu.VirtualInputEvent
function Input:axis(lane, value, paused)
	assert(lane == 1 or lane == 2)
	local delta = self.knobs[lane]:sample(value, paused)
	return VirtualInputEvent(10 + lane, nil, paused and 2 or 1, {delta, 0})
end

return Input
