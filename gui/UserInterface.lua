local class = require("class")
local table_util = require("table_util")
local Inputs = require("gui.input.Inputs")

---@class gui.QueuedInput
---@field event {name: string, time: number, [integer]: any}
---@field modifiers gui.ModifierKeys
---@field x number
---@field y number

---@class gui.UserInterface
---@operator call: gui.UserInterface
---@field screen_manager gui.IScreenManager
---@field inputs gui.Inputs
---@field private input_queue gui.QueuedInput[]
---@field private input_count integer
local UserInterface = class()

local pointer_events = {
	mousepressed = true,
	mousereleased = true,
	mousemoved = true,
	wheelmoved = true,
}

---@param screen_manager gui.IScreenManager
function UserInterface:new(screen_manager)
	self.screen_manager = screen_manager
	self.inputs = Inputs()
	self.input_queue = {}
	self.input_count = 0
end

---keep_previous_visible keeps the outgoing screen active for a transition.
---@param screen gui.Screen
---@param keep_previous_visible boolean?
---@return boolean changed
function UserInterface:setScreen(screen, keep_previous_visible)
	return self.screen_manager:setScreen(screen, keep_previous_visible)
end

function UserInterface:load() end

function UserInterface:unload()
	self.screen_manager:unload()
end

---@private
function UserInterface:drainInputQueue()
	local queue = self.input_queue
	local count = self.input_count
	for i = 1, count do
		local queued = queue[i]
		if pointer_events[queued.event.name] then
			self.inputs.mouse_x = queued.x
			self.inputs.mouse_y = queued.y
		end
		self.inputs:updateActions(queued.event, queued.modifiers)
		if not self.screen_manager:receive(queued.event, queued.modifiers) then
			self.inputs:dispatch(queued.event, queued.modifiers)
		end
		table_util.clear(queued.event)
	end
	-- Events queued by a handler belong to the next frame.
	self.input_count = self.input_count - count
	for i = 1, self.input_count do
		queue[i], queue[count + i] = queue[count + i], queue[i]
	end
end

---@param dt number
function UserInterface:update(dt)
	local mouse_x, mouse_y = love.mouse.getPosition()
	self.inputs:beginFrame(mouse_x, mouse_y)
	-- TODO: Hit-test queued presses and releases at their own coordinates when the cursor has moved.
	self.screen_manager:acceptInputs(self.inputs)
	self:drainInputQueue()
	self.screen_manager:handleInputs(self.inputs)
	self.screen_manager:update(dt)
end

function UserInterface:draw()
	self.screen_manager:draw()
end

---@param event {name: string, time: number, [integer]: any}
---@param modifiers gui.ModifierKeys?
function UserInterface:receive(event, modifiers)
	local index = self.input_count + 1
	local queued = self.input_queue[index]
	if not queued then
		queued = {
			event = {name = "", time = 0},
			modifiers = {control = false, shift = false, alt = false, super = false},
			x = 0, y = 0,
		}
		self.input_queue[index] = queued
	end
	self.input_count = index
	table_util.copy(event, queued.event)
	local keys = queued.modifiers
	if modifiers then
		keys.control, keys.shift = modifiers.control, modifiers.shift
		keys.alt, keys.super = modifiers.alt, modifiers.super
	else
		keys.control = love.keyboard.isDown("lctrl", "rctrl")
		keys.shift = love.keyboard.isDown("lshift", "rshift")
		keys.alt = love.keyboard.isDown("lalt", "ralt")
		keys.super = love.keyboard.isDown("lgui", "rgui") ---@diagnostic disable-line
	end
	if event.name == "wheelmoved" then
		queued.x, queued.y = love.mouse.getPosition()
	elseif pointer_events[event.name] then
		queued.x, queued.y = event[1], event[2]
	end
end

return UserInterface
