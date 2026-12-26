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
	-- The guide specifies one danger fill and dark ink, with no separate hover color.
	danger = {fill = Colors.danger, hover_fill = Colors.danger, ink = Colors.accent_ink, hover_ink = Colors.accent_ink},
}

-- CSS ease = cubic-bezier(0.25, 0.1, 0.25, 1). Invert x with Newton's
-- method only while the 120 ms tween is moving.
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
	normal = {height = 38, font = 14, padding = 22, sprite = "button", focus = "button_focus"},
	small = {height = 26, font = 12, padding = 12, sprite = "button_small", focus = "button_small_focus"},
}

---@class ui.Button : gui.View
---@operator call: ui.Button
---@field text string
---@field variant ui.Button.Variant
---@field size ui.Button.Size
---@field font_size integer Label size in design units, independent of the button rectangle.
---@field hover gui.anim.TweenValue
---@field on_activate fun()?
---@field keyboard_press string?
---@field navigation_focus boolean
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
	self.handles_keyboard_input = true
	self.hover = TweenValue({duration = 0.12, easing = ease})
	self.navigation_focus = false
	self.height = sizes[self.size].height
	self.font_size = sizes[self.size].font
end

---Place a button in design units. The selected size only supplies a default height and source mask.
---@param x number
---@param y number
---@param width number
---@param height number?
---@return ui.Button
function Button:place(x, y, width, height)
	self:setRect(x, y, width, height or sizes[self.size].height)
	return self
end

---@param dt number
function Button:update(dt)
	if not self.effective_enabled then self.keyboard_press = nil end
	local hovered = self.effective_enabled and (self.mouse_over or self.pressed or self.keyboard_press ~= nil)
	local target = hovered and 1 or 0
	if self.hover.target ~= target then self.hover:set(target) end
	self.hover:update(dt)
end

---@param a gui.Color
---@param b gui.Color
---@param amount number
local function blend(a, b, amount)
	Painter.setColorRgb(a[1] + (b[1] - a[1]) * amount,
		a[2] + (b[2] - a[2]) * amount, a[3] + (b[3] - a[3]) * amount)
end

---Natural width in design units for a single-line button, after the viewport is ready.
---@return number
function Button:getPreferredWidth()
	local spec = sizes[self.size]
	return math.ceil(Text.font("Bold", self.font_size):getWidth(self.text) / Text.scale + spec.padding * 2 * self.height / spec.height)
end

---The same painter serves interactive controls and static style-guide samples.
---@param width number
---@param height number
---@param text string
---@param variant ui.Button.Variant
---@param size ui.Button.Size
---@param hover number
---@param focused boolean
---@param enabled boolean
---@param font_size integer?
function Button.drawFace(width, height, text, variant, size, hover, focused, enabled, font_size)
	if width <= 0 or height <= 0 then return end
	local spec, style = sizes[size], styles[variant]
	local strip = Atlas.strips[spec.sprite]
	font_size = font_size or spec.font
	if not enabled then hover, focused = 0, false end
	if not enabled then Painter.setOpacity(0.4) end
	if focused then
		Painter.setColorTable(Colors.accent)
		lg.push("transform")
		-- Focus geometry shares the fill's scale, including the horizontal
		-- cap compression used by very narrow buttons.
		local sy = height / strip.height
		local sx = math.min(sy, width / (strip.left.width + strip.right.width))
		local outset_x, outset_y = 4 * sx, 4 * sy
		lg.translate(-outset_x, -outset_y)
		Atlas.strips[spec.focus]:draw(width + outset_x * 2, height + outset_y * 2)
		lg.pop()
	end
	blend(style.fill, style.hover_fill, hover)
	strip:draw(width, height)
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
		self.focused or self.navigation_focus, self.effective_enabled, self.font_size)
end

---@param e gui.MouseDownEvent
---@return boolean?
function Button:onMouseDown(e)
	if self.effective_enabled and e.button == 1 then return true end
end

---@return boolean
function Button:activate()
	if not self.effective_enabled then return false end
	if self.on_activate then self.on_activate() end
	return true
end

---@param e gui.MouseClickEvent
---@return boolean?
function Button:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	if self.screen and self.screen.inputs then
		self.screen.inputs:setKeyboardFocus(self, {
			control = e.control_pressed, shift = e.shift_pressed, alt = e.alt_pressed, super = e.super_pressed,
		})
	end
	return self:activate()
end

---@param e gui.KeyDownEvent
---@return boolean?
function Button:onKeyDown(e)
	if not self.focused or not self.effective_enabled then return end
	if e.key == "return" or e.key == "kpenter" or e.key == "space" then
		if not e.is_repeated and not self.keyboard_press then self.keyboard_press = e.key end
		return true
	end
end

---@param e gui.KeyUpEvent
---@return boolean?
function Button:onKeyUp(e)
	if e.key ~= self.keyboard_press then return end
	self.keyboard_press = nil
	if self.focused then return self:activate() end
end

function Button:onFocusLost()
	self.keyboard_press = nil
end

return Button
