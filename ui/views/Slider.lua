local View = require("gui.View")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local lg = love.graphics

---@alias ui.Slider.Variant "primary"|"info"|"amber"

---@class ui.Slider.Style
---@field fill_idle string
---@field fill_hot string
---@field color gui.Color
---@field grip_idle string
---@field grip_hot string

---@type table<ui.Slider.Variant, ui.Slider.Style>
local styles = {}
---@type table<ui.Slider.Variant, gui.Color>
local colors = {primary = Colors.accent, info = Colors.cyan, amber = Colors.amber}
for _, variant in ipairs({"primary", "info", "amber"}) do
	---@cast variant ui.Slider.Variant
	styles[variant] = {
		fill_idle = "fader_fill_" .. variant .. "_idle",
		fill_hot = "fader_fill_" .. variant .. "_hot",
		color = colors[variant],
		grip_idle = "fader_grip_" .. variant .. "_idle",
		grip_hot = "fader_grip_" .. variant .. "_hot",
	}
end

---@class ui.Slider : gui.View
---@operator call: ui.Slider
---@field minimum number
---@field maximum number
---@field step number
---@field value number
---@field on_change fun(value: number)?
---@field variant ui.Slider.Variant
---@field private hover gui.anim.TweenValue
---@field private press gui.anim.TweenValue
---@field private grab_offset number?
---@field private target_fraction number
---@field private display_fraction number
---@field private dragging boolean
local Slider = View + {}

local HEIGHT = 38
local TRACK = 28
local GRIP = 20 -- Center travels from 10px to width - 10px.
local RASTER_SCALE = 2
local FOLLOW_RATE = math.log(2) / 0.03 -- 30 ms half-life.

---@param minimum number
---@param maximum number
---@param step number?
---@param value number?
---@param on_change fun(value: number)?
---@param variant ui.Slider.Variant?
function Slider:new(minimum, maximum, step, value, on_change, variant)
	View.new(self)
	assert(minimum > -math.huge and maximum < math.huge and maximum > minimum, "invalid slider range")
	assert(maximum - minimum < math.huge, "slider range is too large")
	step = step or (maximum - minimum) / 100
	assert(step > 0 and step < math.huge, "invalid slider step")
	self.minimum, self.maximum, self.step = minimum, maximum, step
	self.on_change = on_change
	self.variant = variant or "primary"
	self.hover = TweenValue({duration = 0.14, easing = "outCubic"})
	self.press = TweenValue({duration = 0.09, easing = "outCubic"})
	self.handles_mouse_input = true
	self.drag_axis = "horizontal"
	self.height = HEIGHT
	self.dragging = false
	self:setValue(value or minimum)
	self.display_fraction = self.target_fraction
end

---@param x number
---@param y number
---@param width number
---@param height number?
---@return ui.Slider
function Slider:place(x, y, width, height)
	self:setRect(x, y, width, height or HEIGHT)
	return self
end

---@return number
function Slider:getValue()
	return self.value
end

---@param value number
function Slider:setValue(value)
	assert(value == value and math.abs(value) < math.huge, "invalid slider value")
	local low, high, step = self.minimum, self.maximum, self.step
	value = math.min(math.max(value, low), high)
	local snapped = math.min(high, low + math.floor((value - low) / step + 0.5 + 1e-9) * step)
	-- The upper endpoint remains reachable even if the range is not a multiple of the step.
	if high - value < math.abs(snapped - value) then snapped = high end
	self.value = snapped
	self.target_fraction = (snapped - low) / (high - low)
	if not self.screen or not self.screen.inputs or not self.effective_visible or not self.effective_enabled then
		self.display_fraction = self.target_fraction
	end
end

---@private
---@param value number
function Slider:change(value)
	if not self.effective_enabled then return end
	local previous = self.value
	self:setValue(value)
	if self.value ~= previous then
		Sounds.play("slider_tick", 0.8 + 0.22 * self.target_fraction)
		if self.on_change then self.on_change(self.value) end
	end
end

---@private
---@return number grip
---@return number scale
---@return number span
---@return number center
function Slider:geometry()
	local scale = math.min(self.height / HEIGHT, self.width / GRIP)
	local grip = GRIP * scale
	local span = self.width - grip
	return grip, scale, span, grip / 2 + span * self.display_fraction
end

---@private
---@param x number
---@param y number
function Slider:changeAt(x, y)
	local local_x = self.world_transform:inverseTransformPoint(x, y)
	local knob, _, span = self:geometry()
	if span <= 0 then return end
	local fraction = math.min(math.max((local_x - (self.grab_offset or 0) - knob / 2) / span, 0), 1)
	self:change(self.minimum + (self.maximum - self.minimum) * fraction)
end

---@param e gui.MouseDownEvent
---@return boolean?
function Slider:onMouseDown(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	local x = self.world_transform:inverseTransformPoint(e.x, e.y)
	local knob, _, _, center = self:geometry()
	local distance = x - center
	self.grab_offset = math.abs(distance) <= knob / 2 and distance or nil
	-- Defer changes so a vertical drag can scroll the parent without editing the value.
	return true
end

---@param e gui.MouseClickEvent
---@return boolean?
function Slider:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	-- Clicking a moving grip itself must not retarget it backwards.
	if not self.grab_offset then self:changeAt(e.x, e.y) end
	return true
end

---@param e gui.DragStartEvent
---@return boolean?
function Slider:onDragStart(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self.dragging = true
	self:changeAt(e.x, e.y)
	return true
end

---@param e gui.DragEvent
---@return boolean?
function Slider:onDrag(e)
	if e.button ~= 1 or not self.dragging or not self.effective_enabled then return end
	self:changeAt(e.x, e.y)
	return true
end

---@param e gui.DragEndEvent
---@return boolean?
function Slider:onDragEnd(e)
	if e.button ~= 1 then return end
	if self.dragging then self:changeAt(e.x, e.y) end
	self.dragging = false
	return true
end

---@param e gui.MouseUpEvent
function Slider:onMouseUp(e)
	if e.button == 1 then
		self.dragging = false
		self.grab_offset = nil
	end
end

---@param dt number
function Slider:update(dt)
	if self.dragging then
		local inputs = self.screen and self.screen.inputs
		local gesture = inputs and inputs.pointer_gesture
		-- Hiding, culling or disabling a view may cancel capture without an event.
		if not self.effective_enabled or not gesture or not gesture.dragging or gesture.capture_target ~= self then
			self.dragging, self.grab_offset = false, nil
		end
	end

	local enabled = self.effective_enabled
	local hover_target = self:isActive() and 1 or 0
	local press_target = enabled and (self.pressed or self.dragging) and 1 or 0
	if not enabled then
		self.hover:snap(0)
		self.press:snap(0)
	else
		if self.hover.target ~= hover_target then
			self.hover:set(hover_target)
			if hover_target == 1 then Sounds.play("hover") end
		end
		if self.press.target ~= press_target then self.press:set(press_target) end
		self.hover:update(dt)
		self.press:update(dt)
	end

	if not self.effective_enabled then
		self.display_fraction = self.target_fraction
		return
	end
	local delta = self.display_fraction - self.target_fraction
	if delta ~= 0 and dt > 0 then
		-- Exponential decay keeps the same response at every frame rate.
		local remaining = delta * math.exp(-FOLLOW_RATE * dt)
		if math.abs(remaining) * self.width <= 0.2 then
			self.display_fraction = self.target_fraction
		else
			self.display_fraction = self.target_fraction + remaining
		end
	end
end

---@return boolean
function Slider:isActive()
	return self.effective_enabled and (self.mouse_over or self.dragging)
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

---@param idle gui.HorizontalSlice
---@param hot gui.HorizontalSlice
---@param x number
---@param y number
---@param width number
---@param height number
---@param hover number
---@param opacity number
local function blendStrip(idle, hot, x, y, width, height, hover, opacity)
	if width <= 0 or height <= 0 then return end
	if hover < 1 then
		Painter.setOpacity(opacity)
		drawStrip(idle, x, y, width, height)
	end
	if hover > 0 then
		Painter.setOpacity(opacity * hover)
		drawStrip(hot, x, y, width, height)
	end
end

---@param color gui.Color
---@param x number
---@param y number
---@param width number
---@param height number
---@param hover number
---@param opacity number
local function drawFillGlow(color, x, y, width, height, hover, opacity)
	if hover < 1 then
		Painter.setColorTable(color)
		Painter.setOpacity(opacity * (1 - hover))
		drawStrip(Atlas.strips.fader_glow_idle, x, y, width, height)
	end
	if hover > 0 then
		-- The CSS hot fill applies brightness(1.08) to its outer glow.
		Painter.setColorRgb(math.min(color[1] * 1.08, 1), math.min(color[2] * 1.08, 1), math.min(color[3] * 1.08, 1))
		Painter.setOpacity(opacity * hover)
		drawStrip(Atlas.strips.fader_glow_hot, x, y, width, height)
	end
	Painter.setColorRgb(1, 1, 1)
end

---@param sprite gui.AtlasImage
---@param cx number
---@param cy number
---@param sx number
---@param sy number
local function drawCentered(sprite, cx, cy, sx, sy)
	sprite:draw(cx - sprite.width * sx / 2, cy - sprite.height * sy / 2, 0, sx, sy)
end

function Slider:draw()
	if self.width <= 0 or self.height <= 0 then return end
	local _, scale, _, center = self:geometry()
	local cy = self.height / 2
	local track = TRACK * scale
	local top = cy - track / 2
	local inset = 5 * scale -- CSS border (1) + padding (4).
	local fill_width = (self.width - 2 * inset) * self.display_fraction
	local strips, sprites = Atlas.strips, Atlas.sprites
	local style = styles[self.variant]
	local hover, press = self.hover:get(), self.press:get()
	local opacity = self.effective_enabled and 1 or 0.4
	Painter.setColorRgb(1, 1, 1)

	if hover > 0 then
		Painter.setColorTable(style.color)
		Painter.setOpacity(opacity * hover)
		drawStrip(strips.fader_well_bloom, -8 * scale, top - 8 * scale, self.width + 16 * scale, track + 16 * scale)
		Painter.setColorRgb(1, 1, 1)
	end
	Painter.setOpacity(opacity)
	drawStrip(strips.fader_well_idle, 0, top, self.width, track)
	if fill_width > 0 then
		-- The halo includes its baked 4-unit padding on each side.
		drawFillGlow(style.color, scale, top + scale, fill_width + 8 * scale, 26 * scale, hover, opacity)
		blendStrip(strips[style.fill_idle], strips[style.fill_hot], inset, top + inset,
			fill_width, 18 * scale, hover, opacity)
		local hairline_width = fill_width - 8 * scale
		if hairline_width > 0 then
			Painter.setOpacity(opacity)
			local hairline = sprites.fader_hairline
			hairline:draw(inset + 4 * scale, top + inset + 2 * scale, 0,
				hairline_width / hairline.width, scale / hairline.height)
		end
	end

	-- CSS active transform: translate(-50%, -48%) scale(0.96, 1.03).
	local sx = scale / RASTER_SCALE * (1 - 0.04 * press)
	local sy = scale / RASTER_SCALE * (1 + 0.03 * press)
	local grip_y = cy + 0.72 * scale * press
	if hover > 0 then
		Painter.setColorTable(style.color)
		Painter.setOpacity(opacity * hover)
		drawCentered(sprites.fader_grip_bloom, center, grip_y, sx, sy)
		Painter.setColorRgb(1, 1, 1)
	end
	if hover < 1 then
		Painter.setOpacity(opacity)
		drawCentered(sprites[style.grip_idle], center, grip_y, sx, sy)
	end
	if hover > 0 then
		Painter.setOpacity(opacity * hover)
		drawCentered(sprites[style.grip_hot], center, grip_y, sx, sy)
	end
	Painter.setOpacity(1)
end

return Slider
