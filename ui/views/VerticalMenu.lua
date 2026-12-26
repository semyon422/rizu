local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Text = require("ui.Text")
local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local utf8 = require("utf8")
local lg = love.graphics

---@alias ui.views.VerticalMenu.Variant "primary"|"info"|"amber"
---@class ui.views.VerticalMenu.Option
---@field label string
---@field disabled boolean?

---@class ui.views.VerticalMenu.Style
---@field color gui.Color
---@field bright gui.Color
---@field idle string
---@field pressed string

---@type table<ui.views.VerticalMenu.Variant, ui.views.VerticalMenu.Style>
local styles = {
	primary = {color = Colors.accent, bright = {184 / 255, 245 / 255, 66 / 255, 1}, idle = "vmenu_thumb_primary_idle", pressed = "vmenu_thumb_primary_pressed"},
	info = {color = Colors.cyan, bright = {111 / 255, 211 / 255, 1, 1}, idle = "vmenu_thumb_info_idle", pressed = "vmenu_thumb_info_pressed"},
	amber = {color = Colors.amber, bright = {1, 208 / 255, 92 / 255, 1}, idle = "vmenu_thumb_amber_idle", pressed = "vmenu_thumb_amber_pressed"},
}

local ROW_HEIGHT = 38
local GAP = 2
local FONT = 14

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

---@param strip gui.HorizontalSlice
---@param x number
---@param y number
---@param w number
---@param h number
local function drawStrip(strip, x, y, w, h)
	lg.push("transform")
	lg.translate(x, y)
	strip:draw(w, h)
	lg.pop()
end

---@param sprite gui.AtlasImage
---@param x number
---@param y number
---@param w number
---@param h number
local function drawSprite(sprite, x, y, w, h)
	if w > 0 and h > 0 then sprite:draw(x, y, 0, w / sprite.width, h / sprite.height) end
end

---@class ui.views.VerticalMenu : gui.View
---@operator call: ui.views.VerticalMenu
---@field options ui.views.VerticalMenu.Option[]
---@field selected integer
---@field variant ui.views.VerticalMenu.Variant
---@field on_change fun(index: integer)?
---@field row_height number
---@field slide gui.anim.TweenValue
---@field rail gui.anim.TweenValue
---@field hover_fade gui.anim.TweenValue
---@field press gui.anim.TweenValue
---@field hover_index integer?
---@field press_index integer?
---@field press_pulse number
---@field labels string[]
---@field measured_width number?
---@field measured_scale number?
local VerticalMenu = View + {}

---@param options ui.views.VerticalMenu.Option[]
---@param selected integer?
---@param variant ui.views.VerticalMenu.Variant?
---@param on_change fun(index: integer)?
function VerticalMenu:new(options, selected, variant, on_change)
	View.new(self)
	self.options = options
	self.selected = 0
	if selected and options[selected] and not options[selected].disabled then
		self.selected = selected
	else
		for i, option in ipairs(options) do
			if not option.disabled then self.selected = i; break end
		end
	end
	self.variant = variant or "primary"
	self.on_change = on_change
	self.row_height = ROW_HEIGHT
	self.handles_mouse_input = true
	self.slide = TweenValue({value = self.selected, duration = 0.24, easing = ease})
	self.rail = TweenValue({duration = 0.17, easing = ease})
	self.hover_fade = TweenValue({duration = 0.13, easing = "outCubic"})
	self.press = TweenValue({duration = 0.12, easing = "outCubic"})
	self.press_pulse = 0
	self.labels = {}
end

---@param row_height number?
---@return number
function VerticalMenu:getPreferredHeight(row_height)
	local scale = (row_height or self.row_height) / ROW_HEIGHT
	return (math.max(0, #self.options * (ROW_HEIGHT + GAP) - GAP) + 4) * scale
end

---@param x number
---@param y number
---@param width number
---@param row_height number?
---@return ui.views.VerticalMenu
function VerticalMenu:place(x, y, width, row_height)
	self.row_height = math.max(1, row_height or ROW_HEIGHT)
	self:setRect(x, y, width, self:getPreferredHeight())
	return self
end

---@return integer
function VerticalMenu:getSelected()
	return self.selected
end

---@param index integer
function VerticalMenu:setSelected(index)
	if not self.options[index] or self.options[index].disabled or index == self.selected then return end
	local previous = self.selected
	self.selected = index
	if previous > 0 and self.screen and self.effective_enabled and self.effective_visible then
		self.slide:set(index)
	else
		self.slide:snap(index)
	end
end

---@param x number
---@param y number
---@return integer?
function VerticalMenu:optionAt(x, y)
	x, y = self.world_transform:inverseTransformPoint(x, y)
	local scale = self.row_height / ROW_HEIGHT
	local step = (ROW_HEIGHT + GAP) * scale
	if x < 2 * scale or x >= self.width - 2 * scale or y < 2 * scale then return end
	local index = math.floor((y - 2 * scale) / step) + 1
	local option = self.options[index]
	if option and not option.disabled and (y - 2 * scale) % step < self.row_height then return index end
end

---@param e gui.MouseDownEvent
---@return boolean?
function VerticalMenu:onMouseDown(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self.press_index = self:optionAt(e.x, e.y)
	return self.press_index ~= nil
end

---@param e gui.MouseUpEvent
function VerticalMenu:onMouseUp(e)
	if e.button == 1 then self.press_index = nil end
end

---@param e gui.MouseClickEvent
---@return boolean?
function VerticalMenu:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	local index = self:optionAt(e.x, e.y)
	if not index or index ~= self.press_index then return end
	self.press_pulse = 0.045
	Sounds.play("click")
	if index ~= self.selected then
		self:setSelected(index)
		if self.on_change then self.on_change(index) end
	end
	return true
end

---@param dt number
function VerticalMenu:update(dt)
	local inputs = self.screen and self.screen.inputs
	local index = self.effective_enabled and self.mouse_over and inputs and self:optionAt(inputs.mouse_x, inputs.mouse_y) or nil
	if index ~= self.hover_index then
		self.hover_index = index
		if index then
			Sounds.play("hover")
			if self.hover_fade:get() == 0 then self.rail:snap(index) else self.rail:set(index) end
		end
	end
	local hover_target = index and index ~= self.selected and 1 or 0
	if self.hover_fade.target ~= hover_target then self.hover_fade:set(hover_target) end
	if not self.effective_enabled then
		self.press_index = nil
		self.press_pulse = 0
		self.press:snap(0)
		self.slide:snap()
		self.hover_fade:snap(0)
		return
	end
	if not self.pressed then self.press_index = nil end
	local held = self.pressed and self.press_index and self.press_index == index
	local target = (held or self.press_pulse > 0) and 1 or 0
	if self.press.target ~= target then self.press:set(target) end
	self.press_pulse = math.max(0, self.press_pulse - dt)
	self.press:update(dt)
	self.hover_fade:update(dt)
	self.rail:update(dt)
	self.slide:update(dt)
end

---@param font love.Font
---@param label string
---@param width number
---@return string
local function fit(font, label, width)
	if font:getWidth(label) <= width then return label end
	while #label > 0 do
		local last = utf8.offset(label, -1)
		if not last then break end
		label = label:sub(1, last - 1)
		if font:getWidth(label .. "…") <= width then return label .. "…" end
	end
	return ""
end

function VerticalMenu:draw()
	local h = self.row_height
	local scale = h / ROW_HEIGHT
	local w = self.width - 4 * scale
	if w <= 0 or h <= 0 or #self.options == 0 then return end
	local step = h + GAP * scale
	local x = 2 * scale
	local y = x + (self.slide:get() - 1) * step
	local hover_y = x + (self.rail:get() - 1) * step
	local opacity = self.effective_enabled and 1 or 0.42
	local style = styles[self.variant]
	local strips, sprites = Atlas.strips, Atlas.sprites
	local press, hover = self.press:get(), self.hover_fade:get()
	Painter.setColorRgb(1, 1, 1)
	if hover > 0 then
		Painter.setOpacity(opacity * hover)
		drawStrip(strips.vmenu_hover, x, hover_y, w, h)
	end
	if self.selected > 0 then
		if press < 1 then
			Painter.setColorTable(style.color)
			Painter.setOpacity(opacity * (1 - press))
			drawStrip(strips.vmenu_bloom, x - 18 * scale, y - 18 * scale, w + 36 * scale, h + 36 * scale)
		end
		Painter.setColorRgb(1, 1, 1)
		if press < 1 then
			Painter.setOpacity(opacity)
			drawStrip(strips[style.idle], x - scale, y - scale, w + 2 * scale, h + 2 * scale)
		end
		if press > 0 then
			Painter.setOpacity(opacity * press)
			drawStrip(strips[style.pressed], x - scale, y - scale, w + 2 * scale, h + 2 * scale)
		end
		Painter.setOpacity(opacity)
		local brightness = 1 - press * 0.06
		Painter.setColorRgb(brightness, brightness, brightness)
		drawSprite(sprites.switch_hairline, x + 8 * scale, y + 2 * scale, w - 16 * scale, scale)
		local notch = sprites.vmenu_notch_bloom
		local notch_x, notch_y = x + 9.75 * scale, y + h / 2
		Painter.setColorRgb(style.color[1] * brightness, style.color[2] * brightness, style.color[3] * brightness)
		drawSprite(notch, notch_x - notch.width * scale / 4, notch_y - notch.height * scale / 4, notch.width * scale / 2, notch.height * scale / 2)
		Painter.setColorRgb(style.bright[1] * brightness, style.bright[2] * brightness, style.bright[3] * brightness)
		drawSprite(sprites.vmenu_notch, x + 8 * scale, notch_y - 7.5 * scale, 4 * scale, 15 * scale)
	end
	local font = Text.font("Bold", FONT)
	local text_x = x + 20 * scale
	local text_offset = (h - font:getHeight() / Text.scale) / 2 - scale
	local available = math.max(0, w - 32 * scale)
	if self.measured_width ~= available or self.measured_scale ~= Text.scale then
		self.measured_width, self.measured_scale = available, Text.scale
		for i, option in ipairs(self.options) do
			self.labels[i] = fit(font, option.label, available * Text.scale)
		end
	end
	local first, last = 1, #self.options
	local clip = self.clip_rect
	if clip then
		local _, top = self.world_transform:inverseTransformPoint(clip[1], clip[2])
		local _, bottom = self.world_transform:inverseTransformPoint(clip[1], clip[2] + clip[4])
		first = math.max(1, math.floor((top - x) / step) + 1)
		last = math.min(last, math.floor((bottom - x) / step) + 1)
	end
	for i = first, last do
		Painter.setOpacity(opacity * (self.options[i].disabled and 0.42 or 1))
		Painter.setColorTable(i == self.selected and Colors.ink_strong or i == self.hover_index and Colors.ink_soft or Colors.ink_muted)
		Text.print("Bold", FONT, self.labels[i], text_x, x + (i - 1) * step + text_offset)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(1)
end

return VerticalMenu
