local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Colors = require("ui.Colors")
local Text = require("ui.Text")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local lg = love.graphics

---@alias ui.Button.Variant "primary"|"secondary"|"info"|"amber"|"danger"
---@alias ui.Button.Size "normal"|"small"
---@alias ui.Button.Icon "play"|"refresh"|"download"|"star"|"trash"|"save"|"check"

---@class ui.Button.Style
---@field color gui.Color
---@field bright gui.Color
---@field normal string
---@field small string

---@param variant string
---@param color gui.Color
---@param bright gui.Color
---@return ui.Button.Style
local function style(variant, color, bright)
	return {color = color, bright = bright, normal = "button_normal_" .. variant, small = "button_small_" .. variant}
end

---@type table<ui.Button.Variant, ui.Button.Style>
local styles = {
	primary = style("primary", Colors.accent, {184 / 255, 245 / 255, 66 / 255, 1}),
	secondary = style("secondary", {196 / 255, 181 / 255, 253 / 255, 0.38 / 0.44}, {216 / 255, 204 / 255, 1, 1}),
	info = style("info", Colors.cyan, {111 / 255, 211 / 255, 1, 1}),
	amber = style("amber", Colors.amber, {1, 208 / 255, 92 / 255, 1}),
	danger = style("danger", Colors.danger, {1, 115 / 255, 128 / 255, 1}),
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
	normal = {height = 44, font = 14, padding = 18, cap = 38, icon = 16, left = 15, text_offset = 3},
	small = {height = 34, font = 12, padding = 13, cap = 30, icon = 14, left = 11, text_offset = 1},
}

---@class ui.Button : gui.View
---@operator call: ui.Button
---@field text string
---@field variant ui.Button.Variant
---@field size ui.Button.Size
---@field icon ui.Button.Icon?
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
---@param icon ui.Button.Icon?
function Button:new(text, variant, size, on_activate, icon)
	View.new(self)
	self.text = text
	self.variant = variant or "secondary"
	self.size = size or "normal"
	self.on_activate = on_activate
	self.icon = icon
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.14, easing = ease})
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
	if self.hover.target ~= target then
		self.hover:set(target)
		if target == 1 then Sounds.play("hover") end
	end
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

---@return number
function Button:getPreferredWidth()
	local spec = sizes[self.size]
	local scale = self.height / spec.height
	if self.icon and self.text == "" then return self.height end
	local padding = self.icon and (spec.cap + spec.left + spec.padding) or spec.padding * 2
	return math.ceil(Text.font("Bold", self.font_size):getWidth(self.text) / Text.scale + (padding + 6) * scale)
end

---@param strip gui.HorizontalSlice
---@param x number
---@param y number
---@param width number
---@param height number
local function drawStrip(strip, x, y, width, height)
	lg.push("transform")
	lg.translate(x, y)
	strip:draw(width, height)
	lg.pop()
end

---@param sprite gui.AtlasImage
---@param x number
---@param y number
---@param width number
---@param height number
local function drawSprite(sprite, x, y, width, height)
	if width > 0 and height > 0 then
		sprite:draw(x, y, 0, width / sprite.width, height / sprite.height)
	end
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
---@param icon ui.Button.Icon?
function Button.drawFace(width, height, text, variant, size, hover, enabled, font_size, press, icon)
	if width <= 0 or height <= 0 then return end
	local spec, material = sizes[size], styles[variant]
	local scale = height / spec.height
	local opacity = enabled and 1 or 0.42
	local border = 3 * scale
	local icon_only = icon and text == ""
	local cap_width = icon and not icon_only and math.min(spec.cap * scale, math.max(0, width - 2 * border - scale)) or 0
	local strips, sprites = Atlas.strips, Atlas.sprites
	local name = size == "small" and material.small or material.normal
	local padding = 2 * scale
	press = enabled and (press or 0) or 0
	hover = enabled and hover or 0
	local hot = hover * (1 - press)
	font_size = font_size or spec.font

	lg.push("transform")
	lg.translate(0, 1.5 * scale * press)
	if hot > 0 then
		local c = material.color
		Painter.setOpacity(opacity * hot)
		Painter.setColorRgb(math.min(1, c[1] * 1.1), math.min(1, c[2] * 1.1), math.min(1, c[3] * 1.1), c[4])
		drawStrip(strips["button_" .. size .. "_bloom"], -24 * scale, -24 * scale, width + 48 * scale, height + 48 * scale)
	end
	if press > 0 then
		local c = material.color
		Painter.setOpacity(opacity * press)
		Painter.setColorRgb(c[1] * 0.95, c[2] * 0.95, c[3] * 0.95, c[4])
		drawStrip(strips["button_" .. size .. "_edge"], -8 * scale, -8 * scale, width + 16 * scale, height + 16 * scale)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(opacity)
	if hot < 1 and press < 1 then
		drawStrip(strips[name .. "_idle"], -padding, -padding, width + 2 * padding, height + 2 * padding)
	end
	if hover > 0 and press < 1 then
		Painter.setOpacity(opacity * hover)
		drawStrip(strips[name .. "_hot"], -padding, -padding, width + 2 * padding, height + 2 * padding)
	end
	if press > 0 then
		Painter.setOpacity(opacity * press)
		drawStrip(strips[name .. "_pressed"], -padding, -padding, width + 2 * padding, height + 2 * padding)
	end
	Painter.setOpacity(opacity)
	local brightness = 1 + 0.1 * hot - 0.05 * press
	if cap_width > 0 then
		Painter.setColorRgb(brightness, brightness, brightness)
		local cap = sprites["button_" .. size .. "_cap_" .. (variant == "danger" and "danger" or "secondary")]
		drawSprite(cap, border, border, cap_width + scale, height - 2 * border)
	end
	Painter.setColorRgb(brightness, brightness, brightness)
	drawSprite(sprites.button_hairline, 9 * scale, 6 * scale, width - 18 * scale, scale)
	if icon then
		local c = material.bright
		Painter.setColorRgb(math.min(1, c[1] * brightness), math.min(1, c[2] * brightness), math.min(1, c[3] * brightness))
		local icon_size = spec.icon * scale
		local center = icon_only and width / 2 or border + cap_width / 2
		drawSprite(sprites["button_icon_" .. icon], center - icon_size / 2, (height - icon_size) / 2, icon_size, icon_size)
	end
	if text ~= "" then
		Painter.setColorRgb(math.min(1, brightness), math.min(1, brightness), math.min(1, brightness))
		local font = Text.font("Bold", font_size)
		local x = (width + cap_width - font:getWidth(text) / Text.scale) / 2
		if cap_width > 0 then x = x + (spec.left - spec.padding) * scale / 2 end
		local y = (height - font:getHeight() / Text.scale) / 2 - spec.text_offset * scale
		Text.print("Bold", font_size, text, x, y)
	end
	lg.pop()
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(1)
end

function Button:draw()
	Button.drawFace(self.width, self.height, self.text, self.variant, self.size, self.hover:get(),
		self.effective_enabled, self.font_size, self.press:get(), self.icon)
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
	Sounds.play("click")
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
