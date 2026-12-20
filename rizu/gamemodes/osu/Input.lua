local class = require("class")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

---@class rizu.gamemodes.osu.Input
---@operator call: rizu.gamemodes.osu.Input
local Input = class()

Input.bindings = {z = 1, x = 2, [1] = 3, [2] = 4}

---@param bindings table?
function Input:new(bindings)
	self.bindings = bindings or Input.bindings
	self.x, self.y = 256, 192
end

---@param x number
---@param y number
---@return rizu.VirtualInputEvent
function Input:move(x, y)
	self.x, self.y = x, y
	return VirtualInputEvent(0, nil, 1, {x, y})
end

---@param event {name: string, [integer]: any}
---@return rizu.VirtualInputEvent?
function Input:transform(event)
	local id, pressed ---@type integer?, boolean?
	if event.name == "inputchanged" and event[1] == "keyboard" then
		id = self.bindings[event[3]]
		pressed = event[4]
	elseif event.name == "mousepressed" or event.name == "mousereleased" then
		id = self.bindings[event[3]]
		pressed = event.name == "mousepressed"
	end
	if id then
		return VirtualInputEvent(id, pressed, 1, {self.x, self.y})
	end
end

return Input
