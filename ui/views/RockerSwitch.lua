local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Text = require("ui.Text")
local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local lg = love.graphics

---@alias ui.views.RockerSwitch.Variant "primary"|"info"|"amber"|"danger"
---@class ui.views.RockerSwitch.Style
---@field color gui.Color
---@field bright gui.Color
---@field well string
---@field puck string

---@type table<ui.views.RockerSwitch.Variant, ui.views.RockerSwitch.Style>
local styles = {
	primary = {color = Colors.accent, bright = {184 / 255, 245 / 255, 66 / 255, 1}, well = "rocker_well_primary_on", puck = "rocker_puck_primary_on"},
	info = {color = Colors.cyan, bright = {111 / 255, 211 / 255, 1, 1}, well = "rocker_well_info_on", puck = "rocker_puck_info_on"},
	amber = {color = Colors.amber, bright = {1, 208 / 255, 92 / 255, 1}, well = "rocker_well_amber_on", puck = "rocker_puck_amber_on"},
	danger = {color = Colors.danger, bright = {1, 115 / 255, 128 / 255, 1}, well = "rocker_well_danger_on", puck = "rocker_puck_danger_on"},
}

local WIDTH, HEIGHT = 64, 32

---@param t number
---@return number
local function ease(t)
	local u = t
	for _ = 1, 5 do
		local x = ((0.58 * u - 0.24) * u + 0.66) * u
		u = math.min(1, math.max(0, u - (x - t) / ((1.74 * u - 0.48) * u + 0.66)))
	end
	return 1 - (1 - u) ^ 3
end

---@class ui.views.RockerSwitch : gui.View
---@operator call: ui.views.RockerSwitch
---@field label string
---@field value boolean
---@field variant ui.views.RockerSwitch.Variant
---@field on_change fun(value: boolean)?
---@field private slide gui.anim.TweenValue
---@field private lamp gui.anim.TweenValue
---@field private hover gui.anim.TweenValue
---@field private press gui.anim.TweenValue
---@field private press_pulse number
---@field private held_time number
local RockerSwitch = View + {}

---@param label string
---@param value boolean?
---@param variant ui.views.RockerSwitch.Variant?
---@param on_change fun(value: boolean)?
function RockerSwitch:new(label, value, variant, on_change)
	View.new(self)
	self.label = label
	self.value = value or false
	self.variant = variant or "primary"
	self.on_change = on_change
	self.handles_mouse_input = true
	self.width, self.height = WIDTH, HEIGHT
	local initial = self.value and 1 or 0
	self.slide = TweenValue({value = initial, duration = 0.17, easing = ease})
	self.lamp = TweenValue({value = initial, duration = 0.15, easing = "outCubic"})
	self.hover = TweenValue({duration = 0.15, easing = "outCubic"})
	self.press = TweenValue({duration = 0.09, easing = ease})
	self.press_pulse, self.held_time = 0, 0
end

---@param x number
---@param y number
---@param width number
---@param height number?
---@return ui.views.RockerSwitch
function RockerSwitch:place(x, y, width, height)
	self:setRect(x, y, width, height or HEIGHT)
	return self
end

---@return boolean
function RockerSwitch:getValue()
	return self.value
end

---@param value boolean
function RockerSwitch:setValue(value)
	if self.value == value then return end
	self.value = value
	local target = value and 1 or 0
	if not self.screen or not self.screen.inputs or not self.effective_enabled or not self.effective_visible then
		self.slide:snap(target)
		self.lamp:snap(target)
	else
		self.slide:set(target)
		self.lamp:set(target)
	end
end

---@param e gui.MouseDownEvent
---@return boolean?
function RockerSwitch:onMouseDown(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self.held_time = 0
	return true
end

---@param e gui.MouseUpEvent
function RockerSwitch:onMouseUp(e)
	if e.button == 1 then self.held_time = 0 end
end

---@return boolean
function RockerSwitch:toggle()
	if not self.effective_enabled then return false end
	self:setValue(not self.value)
	Sounds.play(self.value and "checkbox_on" or "checkbox_off")
	self.press_pulse = math.max(self.press_pulse, 0.06 - self.held_time)
	self.held_time = 0
	if self.on_change then self.on_change(self.value) end
	return true
end

---@param e gui.MouseClickEvent
---@return boolean?
function RockerSwitch:onMouseClick(e)
	if e.button ~= 1 then return end
	return self:toggle()
end

---@param dt number
function RockerSwitch:update(dt)
	if not self.effective_enabled then
		self.hover:snap(0)
		self.press:snap(0)
		self.press_pulse, self.held_time = 0, 0
		self.slide:snap()
		self.lamp:snap()
		return
	end
	local hovered = self.mouse_over and 1 or 0
	local held = self.pressed and self.mouse_over
	if held then self.held_time = self.held_time + dt end
	local press = (held or self.press_pulse > 0) and 1 or 0
	if self.hover.target ~= hovered then
		self.hover:set(hovered)
		if hovered == 1 then Sounds.play("hover") end
	end
	if self.press.target ~= press then self.press:set(press) end
	self.slide:update(dt)
	self.lamp:update(dt)
	self.hover:update(dt)
	self.press:update(dt)
	self.press_pulse = math.max(0, self.press_pulse - dt)
end

---@param sprite gui.AtlasImage
---@param x number
---@param y number
---@param width number
---@param height number
local function drawSprite(sprite, x, y, width, height)
	sprite:draw(x, y, 0, width / sprite.width, height / sprite.height)
end

---@param sprite gui.AtlasImage
---@param x number
---@param y number
---@param scale number
local function drawCentered(sprite, x, y, scale)
	local w, h = sprite.width * scale / 2, sprite.height * scale / 2
	drawSprite(sprite, x - w / 2, y - h / 2, w, h)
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

function RockerSwitch:draw()
	if self.width <= 0 or self.height <= 0 then return end
	local style = styles[self.variant]
	local scale = math.min(self.width / WIDTH, self.height / HEIGHT)
	local s = scale
	local top = (self.height - HEIGHT * s) / 2
	local cx, cy = WIDTH * s / 2, self.height / 2
	local lamp, hover, press = self.lamp:get(), self.hover:get(), self.press:get()
	local opacity = self.effective_enabled and 1 or 0.42
	local sprites, strips = Atlas.sprites, Atlas.strips

	Painter.setColorTable(style.color)
	if lamp > 0 then
		Painter.setOpacity(opacity * lamp)
		drawCentered(sprites.rocker_well_on_bloom, cx, cy, s)
	end
	if hover > 0 then
		Painter.setOpacity(opacity * hover)
		drawCentered(sprites.rocker_well_hover_bloom, cx, cy, s)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(opacity)
	if lamp < 1 then drawSprite(sprites.rocker_well_off, 0, top, WIDTH * s, HEIGHT * s) end
	if lamp > 0 then
		Painter.setOpacity(opacity * lamp)
		drawSprite(sprites[style.well], 0, top, WIDTH * s, HEIGHT * s)
	end

	Painter.setOpacity(opacity)
	Painter.setColorRgb(1, 1, 1, 0.12)
	drawSprite(sprites.rocker_dot, 12 * s, cy - 2.5 * s, 5 * s, 5 * s)
	Painter.setColorRgb(style.color[1], style.color[2], style.color[3], 0.22)
	drawSprite(sprites.rocker_slit, 49 * s, cy - 5 * s, 2 * s, 10 * s)

	local x = (4 + (28 - 4 * press) * self.slide:get()) * s
	local y = top + 4 * s
	local width, height = (28 + 4 * press) * s, 24 * s
	Painter.setColorRgb(0, 0, 0)
	if lamp < 1 then
		Painter.setOpacity(opacity * (1 - lamp))
		drawStrip(strips.rocker_puck_off_shadow, x - 8 * s, y - 8 * s, width + 16 * s, height + 16 * s)
	end
	if lamp > 0 then
		Painter.setOpacity(opacity * lamp)
		drawStrip(strips.rocker_puck_on_shadow, x - 8 * s, y - 8 * s, width + 16 * s, height + 16 * s)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(opacity)
	if lamp < 1 then drawStrip(strips.rocker_puck_off, x, y, width, height) end
	if lamp > 0 then
		Painter.setOpacity(opacity * lamp)
		drawStrip(strips[style.puck], x, y, width, height)
	end
	Painter.setOpacity(opacity)
	drawSprite(sprites.rocker_hairline, x + 4 * s, y + 2 * s, width - 8 * s, s)
	local notch_x, notch_y = x + width / 2, cy - s
	if lamp > 0 then
		Painter.setColorTable(style.color)
		Painter.setOpacity(opacity * lamp)
		drawCentered(sprites.rocker_notch_bloom, notch_x, notch_y, s)
	end
	Painter.setOpacity(opacity)
	Painter.setColorRgb(
		16 / 255 + (style.bright[1] - 16 / 255) * lamp,
		14 / 255 + (style.bright[2] - 14 / 255) * lamp,
		24 / 255 + (style.bright[3] - 24 / 255) * lamp,
		0.55 + 0.45 * lamp)
	drawSprite(sprites.rocker_notch, notch_x - 1.5 * s, notch_y - 5.5 * s, 3 * s, 11 * s)

	local label_x = (WIDTH + 12) * s
	if self.label ~= "" and self.width > label_x then
		local brightness = math.max(lamp, hover)
		local ink = Colors.ink_soft
		Painter.setColorRgb(ink[1] + (1 - ink[1]) * brightness, ink[2] + (1 - ink[2]) * brightness, ink[3] + (1 - ink[3]) * brightness)
		local font = Text.font("Bold", 14)
		local sx, sy, sw, sh = Painter.addScissor(label_x, 0, self.width - label_x, self.height)
		Text.print("Bold", 14, self.label, label_x, cy - font:getHeight() / Text.scale / 2)
		Painter.restoreScissor(sx, sy, sw, sh)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(1)
end

return RockerSwitch
