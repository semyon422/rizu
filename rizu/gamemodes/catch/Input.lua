local class = require("class")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

---@class rizu.gamemodes.catch.Input
---@operator call: rizu.gamemodes.catch.Input
local Input = class()
Input.bindings = {left = 1, right = 2, lshift = 3, a = 4, d = 5, rshift = 6}

---@param bindings table?
function Input:new(bindings)
	self.bindings = bindings or Input.bindings
end

---@param event {name: string, [integer]: any}
---@return rizu.VirtualInputEvent?
function Input:transform(event)
	if event.name ~= "keypressed" and event.name ~= "keyreleased" then return end
	local id = self.bindings[event[1]]
	if id then return VirtualInputEvent(id, event.name == "keypressed", 1) end
end

return Input
