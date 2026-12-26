local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Colors = require("ui.Colors")
local Text = require("ui.Text")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local lg = love.graphics

---@alias ui.Button.Variant "primary"|"secondary"|"danger"
---@alias ui.Button.Size "normal"|"small"

---@class ui.Button.Style
---@field fill gui.Color
---@field hover_fill gui.Color
---@field ink gui.Color
---@field hover_ink gui.Color

---@type table<ui.Button.Variant, ui.Button.Style>
local styles = {
	primary = {fill = Colors.accent, hover_fill = Colors.accent_hover, ink = Colors.accent_ink, hover_ink = Colors.accent_ink},
	secondary = {fill = Colors.button, hover_fill = Colors.button_hover, ink = Colors.ink_strong, hover_ink = Colors.cyan},
	danger = {fill = Colors.danger, hover_fill = Colors.danger, ink = Colors.accent_ink, hover_ink = Colors.accent_ink},
}

-- Invert CSS ease (0.25, 0.1, 0.25, 1) to map elapsed time to progress.
---@param t number
---@return number
local function ease(t)
	local u = t
	for _ = 1, 5 do
		local x = ((u - 0.75) * u + 0.75) * u
		local derivative = (3 * u - 1.5) * u + 0.75
		u = math.min(1, math.max(0, u - (x - t) / derivative))
	end
	return ((-1.7 * u + 2.4) * u + 0.3) * u
end

local sizes = {
	normal = {height = 38, font = 14, padding = 22, sprite = "button"},
	small = {height = 26, font = 12, padding = 12, sprite = "button_small"},
}

---@class ui.Button : gui.View
---@operator call: ui.Button
---@field text string
---@field variant ui.Button.Variant
---@field size ui.Button.Size
---@field font_size integer Label size in design units, independent of the button rectangle.
---@field hover gui.anim.TweenValue
---@field press gui.anim.TweenValue
---@field press_pulse number
---@field held_time number
---@field pointer_down boolean
---@field on_activate fun()?
local Button = View + {}

---@param text string
---@param variant ui.Button.Variant?
---@param size ui.Button.Size?
---@param on_activate fun()?
function Button:new(text, variant, size, on_activate)
	View.new(self)
	self.text = text
	self.variant = variant or "secondary"
	self.size = size or "normal"
	self.on_activate = on_activate
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.12, easing = ease})
	self.press = TweenValue({duration = 0.045, easing = "outCubic"})
	self.press_pulse = 0
	self.held_time = 0
	self.pointer_down = false
	self.height = sizes[self.size].height
	self.font_size = sizes[self.size].font
end

---@param x number
---@param y number
---@param width number
---@param height number?
---@return ui.Button
function Button:place(x, y, width, height)
	self:setRect(x, y, width, height or sizes[self.size].height)
	return self
end

function Button:clearPress()
	self.pointer_down, self.press_pulse, self.held_time = false, 0, 0
	self.press:snap(0)
end

---@param dt number
function Button:update(dt)
	if not self.effective_enabled then self:clearPress() end
	if not self.pressed and self.pointer_down then
		self.pointer_down, self.held_time = false, 0
	end

	local held = self.effective_enabled and self.pointer_down and self.mouse_over
	if held then self.held_time = self.held_time + math.max(0, dt) end
	local hovered = self.effective_enabled and (self.mouse_over or held)
	local target = hovered and 1 or 0
	if self.hover.target ~= target then self.hover:set(target) end
	self.hover:update(dt)

	-- A visual pulse preserves clicks that occur between updates.
	local pressed = self.effective_enabled and (held or self.press_pulse > 0)
	local press_target = pressed and 1 or 0
	if self.press.target ~= press_target then
		self.press.duration = pressed and 0.045 or 0.115
		self.press:set(press_target)
	end
	self.press:update(dt)
	self.press_pulse = math.max(0, self.press_pulse - math.max(0, dt))
end

---@param a gui.Color
---@param b gui.Color
---@param amount number
---@param brightness number?
local function blend(a, b, amount, brightness)
	brightness = brightness or 1
	Painter.setColorRgb((a[1] + (b[1] - a[1]) * amount) * brightness,
		(a[2] + (b[2] - a[2]) * amount) * brightness, (a[3] + (b[3] - a[3]) * amount) * brightness)
end

---@return number
function Button:getPreferredWidth()
	local spec = sizes[self.size]
	return math.ceil(Text.font("Bold", self.font_size):getWidth(self.text) / Text.scale + spec.padding * 2 * self.height / spec.height)
end

---@param width number
---@param height number
---@param text string
---@param variant ui.Button.Variant
---@param size ui.Button.Size
---@param hover number
---@param enabled boolean
---@param font_size integer?
---@param press number?
function Button.drawFace(width, height, text, variant, size, hover, enabled, font_size, press)
	if width <= 0 or height <= 0 then return end
	local spec, style = sizes[size], styles[variant]
	local strip = Atlas.strips[spec.sprite]
	font_size = font_size or spec.font
	press = enabled and (press or 0) or 0
	if not enabled then hover = 0 end
	if not enabled then Painter.setOpacity(0.4) end
	if press > 0 then
		local scale = 1 - 0.035 * press
		lg.push("transform")
		lg.translate(width / 2, height / 2)
		lg.scale(scale)
		lg.translate(-width / 2, -height / 2)
	end
	blend(style.fill, style.hover_fill, hover, 1 - 0.08 * press)
	strip:draw(width, height)
	-- Undo compression before drawing pixel-native text.
	if press > 0 then lg.pop() end
	blend(style.ink, style.hover_ink, hover)
	local font = Text.font("Bold", font_size)
	local x = (width - font:getWidth(text) / Text.scale) / 2
	local y = (height - font:getHeight() / Text.scale) / 2
	Text.print("Bold", font_size, text, x, y)
	Painter.setColorRgb(1, 1, 1)
	if not enabled then Painter.setOpacity(1) end
end

function Button:draw()
	Button.drawFace(self.width, self.height, self.text, self.variant, self.size, self.hover:get(),
		self.effective_enabled, self.font_size, self.press:get())
end

---@param e gui.MouseDownEvent
---@return boolean?
function Button:onMouseDown(e)
	if self.effective_enabled and e.button == 1 then
		self.pointer_down = true
		self.held_time = 0
		return true
	end
end

---@param e gui.MouseUpEvent
function Button:onMouseUp(e)
	if e.button == 1 then self.pointer_down, self.held_time = false, 0 end
end

---@return boolean
function Button:activate()
	if not self.effective_enabled then return false end
	local screen = self.screen
	self.press_pulse = math.max(self.press_pulse, 0.045 - self.held_time)
	self.held_time = 0
	if self.on_activate then self.on_activate() end
	-- Discard the press pulse after screen changes so it cannot replay later.
	if not self.effective_enabled or not self.effective_visible
		or (screen and (self.screen ~= screen or not screen.inputs))
	then
		self:clearPress()
	end
	return true
end

---@param e gui.MouseClickEvent
---@return boolean?
function Button:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self.pointer_down = false
	return self:activate()
end

return Button
