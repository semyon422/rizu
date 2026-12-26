local IScreenManager = require("gui.IScreenManager")
local Viewport = require("ui2.Viewport")
local Policy = require("ui2.Policy")

---@class ui2.ScreenManager : gui.IScreenManager
---@operator call: ui2.ScreenManager
---@field viewport ui2.Viewport
---@field screen_registry gui.Screen[]
---@field visible_screens gui.Screen[]
---@field overlay gui.Screen?
---@field input_screen gui.Screen?
---@field private registered {[gui.Screen]: boolean}
---@field private outgoing {[gui.Screen]: boolean}
local ScreenManager = IScreenManager + {}

function ScreenManager:new()
	self.viewport = Viewport()
	self.screen_registry = {}
	self.visible_screens = {}
	self.registered = {}
	self.outgoing = {}
end

---@param screen gui.Screen
function ScreenManager:register(screen)
	assert(not self.registered[screen], "screen already registered")
	self.registered[screen] = true
	self.screen_registry[#self.screen_registry + 1] = screen
	screen:load()
end

---@param screens gui.Screen[]
function ScreenManager:registerAll(screens)
	for _, screen in ipairs(screens) do self:register(screen) end
end

---@param overlay gui.Screen
function ScreenManager:setOverlay(overlay)
	assert(not self.overlay, "overlay already registered")
	self:register(overlay)
	self.overlay = overlay
end

---@param screen gui.Screen
function ScreenManager:hide(screen)
	assert(screen ~= self.input_screen, "cannot hide active screen")
	self.outgoing[screen] = nil
	for i, visible in ipairs(self.visible_screens) do
		if visible == screen then
			table.remove(self.visible_screens, i)
			return
		end
	end
end

---@param screen gui.Screen
---@param keep_previous_visible boolean?
---@return boolean
function ScreenManager:setScreen(screen, keep_previous_visible)
	assert(self.registered[screen] and screen ~= self.overlay, "expected a registered navigation screen")
	local previous = self.input_screen
	if previous == screen or (previous and previous:exit() == false) then return false end
	if previous then
		self.input_screen = nil
		if previous.inputs then
			previous.inputs:clearSubtree(previous.root)
			previous.inputs = nil
		end
		self:hide(previous)
	end
	-- A returning screen may still be fading out.
	self:hide(screen)
	local visible = self.visible_screens
	if previous and keep_previous_visible then
		self.outgoing[previous] = true
		if previous.draw_over_next_screen then
			visible[#visible + 1] = screen
			visible[#visible + 1] = previous
		else
			visible[#visible + 1] = previous
			visible[#visible + 1] = screen
		end
	else
		visible[#visible + 1] = screen
	end
	self.input_screen = screen
	screen:enter()
	return true
end

---@param size ui2.Size
function ScreenManager:resize(size)
	local scale = Policy.scale(size)
	local x = math.floor((size.width - Policy.width * scale) / 2 + 0.5)
	local y = math.floor((size.height - Policy.height * scale) / 2 + 0.5)
	for _, screen in ipairs(self.screen_registry) do
		screen.width, screen.height = size.logical_width, size.logical_height
		screen.ui_scale = scale / size.dpi
		screen.root:setRect(x / scale, y / scale, Policy.width, Policy.height)
		screen:invalidateLayout()
		screen:flush()
	end
end

---@param event {name: string, time: number, [integer]: any}
---@param modifiers gui.ModifierKeys?
---@return boolean?
function ScreenManager:receive(event, modifiers)
	if event.name == "resize" or event.name == "visible" then
		self.viewport:resize()
	end
	if not self.viewport:ready() then
		if event.name == "keypressed" and event[1] == "escape" then love.event.quit() end
		return true
	end
	if self.overlay and self.overlay:receive(event, modifiers) then return true end
	if self.input_screen then return self.input_screen:receive(event, modifiers) end
end

---@param inputs gui.Inputs
function ScreenManager:acceptInputs(inputs)
	if not self.viewport:ready() then return end
	if self.overlay then self.overlay:acceptInputs(inputs) end
	if self.input_screen then self.input_screen:acceptInputs(inputs) end
end

---@param inputs gui.Inputs
function ScreenManager:handleInputs(inputs)
	if not self.viewport:ready() then return end
	local active = self.input_screen
	if self.overlay then self.overlay:handleInputs(inputs) end
	if active then active:handleInputs(inputs) end
end

---@param dt number
function ScreenManager:update(dt)
	local size = self.viewport:update()
	if size then self:resize(size) end
	if not self.viewport:ready() then return end
	dt = math.min(dt, 0.1)
	for _, screen in ipairs(self.visible_screens) do screen:update(dt) end
	for screen in pairs(self.outgoing) do
		if not screen:isTransitionActive() then self:hide(screen) end
	end
	if self.overlay then self.overlay:update(dt) end
end

function ScreenManager:draw()
	if not self.viewport:beginFrame() then return end
	for _, screen in ipairs(self.visible_screens) do screen:draw() end
	if self.overlay then self.overlay:draw() end
end

function ScreenManager:unload()
	if self.input_screen then self.input_screen:exit() end
	for _, screen in ipairs(self.screen_registry) do screen:unload() end
	self.viewport:unload()
	self.input_screen, self.overlay = nil, nil
	self.screen_registry, self.visible_screens = {}, {}
	self.registered, self.outgoing = {}, {}
end

return ScreenManager
