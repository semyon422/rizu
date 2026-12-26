local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Text = require("ui.Text")
local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local lg = love.graphics

---@alias ui.views.Switch.Variant "primary"|"info"|"amber"

---@class ui.views.Switch.Option
---@field label string
---@field width number

---@class ui.views.Switch.Style
---@field idle string
---@field pressed string
---@field color gui.Color

---@type table<ui.views.Switch.Variant, ui.views.Switch.Style>
local styles = {
	primary = {idle = "switch_thumb_primary_idle", pressed = "switch_thumb_primary_pressed", color = Colors.accent},
	info = {idle = "switch_thumb_info_idle", pressed = "switch_thumb_info_pressed", color = Colors.cyan},
	amber = {idle = "switch_thumb_amber_idle", pressed = "switch_thumb_amber_pressed", color = Colors.amber},
}

local HEIGHT = 46
local FONT = 13

-- Invert the CSS (0.22, 1, 0.36, 1) easing curve.
---@param t number
---@return number
local function ease(t)
	local u = t
	for _ = 1, 5 do
		local x = ((0.58 * u - 0.24) * u + 0.66) * u
		local derivative = (1.74 * u - 0.48) * u + 0.66
		u = math.min(1, math.max(0, u - (x - t) / derivative))
	end
	return 1 - (1 - u) ^ 3
end

---@class ui.views.Switch : gui.View
---@operator call: ui.views.Switch
---@field options ui.views.Switch.Option[]
---@field selected integer
---@field variant ui.views.Switch.Variant
---@field on_change fun(index: integer)?
---@field private positions number[]
---@field private widths number[]
---@field private layout_width number?
---@field private layout_height number?
---@field private scale number
---@field private slide_x gui.anim.TweenValue
---@field private slide_width gui.anim.TweenValue
---@field private press gui.anim.TweenValue
---@field private press_index integer?
---@field private hover_index integer?
---@field private press_pulse number
local Switch = View + {}

---@param options ui.views.Switch.Option[]
---@param selected integer?
---@param variant ui.views.Switch.Variant?
---@param on_change fun(index: integer)?
function Switch:new(options, selected, variant, on_change)
	View.new(self)
	self.options = options
	self.selected = options[selected or 1] and (selected or 1) or 1
	self.variant = variant or "primary"
	self.on_change = on_change
	self.height = HEIGHT
	self.handles_mouse_input = true
	self.positions, self.widths = {}, {}
	self.scale = 1
	self.slide_x = TweenValue({duration = 0.24, easing = ease})
	self.slide_width = TweenValue({duration = 0.24, easing = ease})
	self.press = TweenValue({duration = 0.12, easing = "outCubic"})
	self.press_pulse = 0
end

---@param height number?
---@return number
function Switch:getPreferredWidth(height)
	local width = 10 + 2 * math.max(0, #self.options - 1)
	for _, option in ipairs(self.options) do
		width = width + math.max(0, option.width)
	end
	return width * (height or HEIGHT) / HEIGHT
end

---@param x number
---@param y number
---@param width number?
---@param height number?
---@return ui.views.Switch
function Switch:place(x, y, width, height)
	height = height or HEIGHT
	self:setRect(x, y, width or self:getPreferredWidth(height), height)
	self:afterLayout()
	return self
end

function Switch:afterLayout()
	if self.layout_width == self.width and self.layout_height == self.height then return end
	self.layout_width, self.layout_height = self.width, self.height
	local n = #self.options
	local chrome = 10 + 2 * math.max(0, n - 1)
	local scale = math.min(self.height / HEIGHT, self.width / chrome)
	self.scale = scale
	local available = math.max(0, self.width - chrome * scale)
	local total = 0
	for i, option in ipairs(self.options) do
		local width = math.max(0, option.width)
		self.widths[i] = width
		total = total + width
	end
	local x = 5 * scale
	for i = 1, n do
		local width = total > 0 and self.widths[i] / total * available or 0
		self.positions[i], self.widths[i] = x, width
		x = x + width + 2 * scale
	end
	self.slide_x:snap(self.positions[self.selected] or 0)
	self.slide_width:snap(self.widths[self.selected] or 0)
end

---@return integer
function Switch:getSelected()
	return self.selected
end

---@param index integer
function Switch:setSelected(index)
	if not self.options[index] or self.selected == index then return end
	self.selected = index
	local x, width = self.positions[index], self.widths[index]
	if not x or not width then return end
	if self.screen and self.screen.inputs and self.effective_enabled and self.effective_visible then
		self.slide_x:set(x)
		self.slide_width:set(width)
	else
		self.slide_x:snap(x)
		self.slide_width:snap(width)
	end
end

---@private
---@param x number
---@param y number
---@return integer?
function Switch:optionAt(x, y)
	x, y = self.world_transform:inverseTransformPoint(x, y)
	local top = (self.height - HEIGHT * self.scale) / 2 + 5 * self.scale
	if y < top or y >= top + 36 * self.scale then return end
	for i, left in ipairs(self.positions) do
		if x >= left and x < left + self.widths[i] then return i end
	end
end

---@param e gui.MouseDownEvent
---@return boolean?
function Switch:onMouseDown(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self.press_index = self:optionAt(e.x, e.y)
	return self.press_index ~= nil
end

---@param e gui.MouseUpEvent
function Switch:onMouseUp(e)
	if e.button == 1 then self.press_index = nil end
end

---@param e gui.MouseClickEvent
---@return boolean?
function Switch:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	local index = self:optionAt(e.x, e.y)
	if not index or index ~= self.press_index then return end
	self.press_pulse = 0.045
	if index ~= self.selected then
		Sounds.play("click")
		self:setSelected(index)
		if self.on_change then self.on_change(index) end
	end
	return true
end

---@param dt number
function Switch:update(dt)
	local inputs = self.screen and self.screen.inputs
	local hovered = self.effective_enabled and self.mouse_over and inputs and self:optionAt(inputs.mouse_x, inputs.mouse_y) or nil
	if hovered and hovered ~= self.hover_index then Sounds.play("hover") end
	self.hover_index = hovered
	if not self.effective_enabled then
		self.press_index, self.hover_index = nil, nil
		self.press_pulse = 0
		self.press:snap(0)
		self.slide_x:snap()
		self.slide_width:snap()
		return
	end
	if not self.pressed then self.press_index = nil end
	local held = self.pressed and self.press_index and self.press_index == self.hover_index
	local target = (held or self.press_pulse > 0) and 1 or 0
	if self.press.target ~= target then self.press:set(target) end
	self.press:update(dt)
	self.press_pulse = math.max(0, self.press_pulse - dt)
	self.slide_x:update(dt)
	self.slide_width:update(dt)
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

function Switch:draw()
	if self.width <= 0 or self.height <= 0 then return end
	local scale = self.scale
	local style = styles[self.variant]
	local press = self.press:get()
	local opacity = self.effective_enabled and 1 or 0.42
	local strips, sprites = Atlas.strips, Atlas.sprites
	local y = (self.height - HEIGHT * scale) / 2
	Painter.setOpacity(opacity)
	Painter.setColorRgb(1, 1, 1)
	drawStrip(strips.switch_well, 0, y, self.width, HEIGHT * scale)
	local left, width = self.slide_x:get(), self.slide_width:get()
	if width > 0 then
		local top = y + 5 * scale
		if press < 1 then
			Painter.setColorTable(style.color)
			Painter.setOpacity(opacity * (1 - press))
			drawStrip(strips.switch_bloom, left - 14 * scale, top - 16 * scale, width + 28 * scale, 68 * scale)
			Painter.setColorRgb(1, 1, 1)
			Painter.setOpacity(opacity)
			drawStrip(strips[style.idle], left - scale, top - scale, width + 2 * scale, 38 * scale)
		end
		if press > 0 then
			Painter.setOpacity(opacity * press)
			drawStrip(strips[style.pressed], left - scale, top - scale, width + 2 * scale, 38 * scale)
		end
		local hairline_width = width - 12 * scale
		if hairline_width > 0 then
			Painter.setOpacity(opacity)
			local brightness = 1 - 0.06 * press
			Painter.setColorRgb(brightness, brightness, brightness)
			local hairline = sprites.switch_hairline
			hairline:draw(left + 6 * scale, top + 2 * scale, 0, hairline_width / hairline.width, scale / hairline.height)
		end
	end
	Painter.setOpacity(opacity)
	local font = Text.font("Bold", FONT)
	local text_y = (self.height - font:getHeight() / Text.scale) / 2 - scale
	for i, option in ipairs(self.options) do
		local label = option.label
		Painter.setColorTable(i == self.selected and Colors.ink_strong or i == self.hover_index and Colors.ink_soft or Colors.ink_muted)
		local text_x = self.positions[i] + (self.widths[i] - font:getWidth(label) / Text.scale) / 2
		Text.print("Bold", FONT, label, text_x, text_y)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(1)
end

return Switch
