local class = require("class")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

---@class rizu.gamemodes.taiko.Input
---@operator call: rizu.gamemodes.taiko.Input
local Input = class()
---@type {[string]: integer}
Input.bindings = {f = 1, j = 2, d = 3, k = 4}

---@param bindings table?
function Input:new(bindings)
	self.bindings = bindings or Input.bindings
end

---@param event table
---@return rizu.VirtualInputEvent?
function Input:transform(event)
	if event.name ~= "keypressed" and event.name ~= "keyreleased" then return end
	local id = self.bindings[event[1]]
	if not id then return end
	return VirtualInputEvent(id, event.name == "keypressed", 1)
end

return Input
