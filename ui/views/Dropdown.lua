local View = require("gui.View")
local ScrollView = require("gui.ScrollView")
local NineSliceUsage = require("gui.NineSliceUsage")
local Atlas = require("ui.Atlas")
local Sounds = require("ui.Sounds")
local Text = require("ui.Text")
local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local utf8 = require("utf8")
local lg = love.graphics

---@alias ui.views.Dropdown.Variant "primary"|"info"|"amber"
---@alias ui.views.Dropdown.Icon "display"|"audio"|"clock"
---@class ui.views.Dropdown.Option
---@field label string
---@field description string?
---@field disabled boolean?

---@class ui.views.Dropdown.Style
---@field color gui.Color
---@field bright gui.Color
---@field hot string
---@field open string
---@field glider string
---@field tray string

---@type table<ui.views.Dropdown.Variant, ui.views.Dropdown.Style>
local styles = {
	primary = {color = Colors.accent, bright = {184 / 255, 245 / 255, 66 / 255, 1}, hot = "dropdown_primary_hot", open = "dropdown_primary_open", glider = "dropdown_glider_primary", tray = "dropdown_tray_primary"},
	info = {color = Colors.cyan, bright = {111 / 255, 211 / 255, 1, 1}, hot = "dropdown_info_hot", open = "dropdown_info_open", glider = "dropdown_glider_info", tray = "dropdown_tray_info"},
	amber = {color = Colors.amber, bright = {1, 208 / 255, 92 / 255, 1}, hot = "dropdown_amber_hot", open = "dropdown_amber_open", glider = "dropdown_glider_amber", tray = "dropdown_tray_amber"},
}

local HEIGHT = 46

---@class ui.views.Dropdown : gui.View
---@operator call: ui.views.Dropdown
---@field host ui.views.DropdownHost
---@field options ui.views.Dropdown.Option[]
---@field selected integer
---@field variant ui.views.Dropdown.Variant
---@field icon ui.views.Dropdown.Icon
---@field on_change fun(index: integer)?
---@field popup ui.views.Dropdown.Popup?
---@field open boolean
---@field hover gui.anim.TweenValue
---@field press gui.anim.TweenValue
---@field lamp gui.anim.TweenValue
---@field label_cache string?
---@field label_key number?
---@field label_index integer?
local Dropdown = View + {}

---@class ui.views.Dropdown.Popup : gui.View
---@operator call: ui.views.Dropdown.Popup
---@field owner ui.views.Dropdown
---@field tray gui.View
---@field scroll gui.ScrollView
---@field frame_sprite gui.NineSliceUsage
---@field rows number[]
---@field heights number[]
---@field labels string[]
---@field descriptions string[]
---@field measured_width number?
---@field measured_selection integer?
---@field scale number
---@field total_height number
---@field up boolean
---@field closing boolean
---@field reveal gui.anim.TweenValue
---@field fade gui.anim.TweenValue
---@field slide gui.anim.TweenValue
---@field slide_height gui.anim.TweenValue
---@field active integer
---@field pressed_index integer?
---@field hover_index integer?
---@field next_dropdown ui.views.Dropdown?
---@field age number
---@field initial_scroll boolean
---@field window_width number
---@field window_height number
---@field ui_scale number
---@field tray_x number
---@field tray_y number
---@field anchor_x number?
---@field anchor_y number?
---@field anchor_width number?
---@field anchor_height number?
local Popup = View + {}

---@param value number
---@return number
local function ease(value)
	local u = value
	for _ = 1, 5 do
		local x = ((0.58 * u - 0.24) * u + 0.66) * u
		u = math.min(1, math.max(0, u - (x - value) / ((1.74 * u - 0.48) * u + 0.66)))
	end
	return 1 - (1 - u) ^ 3
end

---@param strip gui.HorizontalSlice
---@param x number
---@param y number
---@param width number
---@param height number
local function drawStrip(strip, x, y, width, height)
	if width <= 0 or height <= 0 then return end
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
	if width > 0 and height > 0 then sprite:draw(x, y, 0, width / sprite.width, height / sprite.height) end
end

---@param name string
---@return gui.NineSliceUsage
local function nine(name)
	local sprites = {} ---@type gui.NineSliceSprites
	for i = 1, 9 do sprites[i] = Atlas.sprites[name .. "_" .. i] end
	return NineSliceUsage(sprites)
end

---@param usage gui.NineSliceUsage
---@param x number
---@param y number
---@param width number
---@param height number
---@param scale number
local function drawNine(usage, x, y, width, height, scale)
	lg.push("transform")
	lg.translate(x, y)
	lg.scale(scale / 2)
	usage:draw(width * 2 / scale, height * 2 / scale)
	lg.pop()
end

---@param font love.Font
---@param text string
---@param width number
---@return string
local function fit(font, text, width)
	if font:getWidth(text) <= width then return text end
	local suffix = "…"
	while #text > 0 do
		local last = utf8.offset(text, -1)
		if not last then break end
		text = text:sub(1, last - 1)
		if font:getWidth(text .. suffix) <= width then return text .. suffix end
	end
	return ""
end

---@param host ui.views.DropdownHost
---@param options ui.views.Dropdown.Option[]
---@param selected integer?
---@param variant ui.views.Dropdown.Variant?
---@param on_change fun(index: integer)?
---@param icon ui.views.Dropdown.Icon?
function Dropdown:new(host, options, selected, variant, on_change, icon)
	View.new(self)
	self.host = host
	self.options = options
	self.selected = options[selected or 1] and (selected or 1) or 1
	self.variant = variant or "primary"
	self.icon = icon or "display"
	self.on_change = on_change
	self.height = HEIGHT
	self.handles_mouse_input = true
	self.open = false
	self.hover = TweenValue({duration = 0.14, easing = "outCubic"})
	self.press = TweenValue({duration = 0.09, easing = "outCubic"})
	self.lamp = TweenValue({duration = 0.24, easing = ease})
end

---@param x number
---@param y number
---@param width number
---@param height number?
---@return ui.views.Dropdown
function Dropdown:place(x, y, width, height)
	self:setRect(x, y, width, height or HEIGHT)
	return self
end

---@return integer
function Dropdown:getSelected()
	return self.selected
end

---@param index integer
function Dropdown:setSelected(index)
	if not self.options[index] or self.options[index].disabled then return end
	self.selected = index
end

---@param immediate boolean?
function Dropdown:close(immediate)
	if self.popup then self.popup:close(immediate) end
end

function Dropdown:openMenu()
	if not self.effective_enabled or not self.screen or #self.options == 0 then return end
	if self.open then self:close(); return end
	if self.host.screen ~= self.screen then return end
	local popup = Popup(self)
	self.host:open(popup)
	self.popup = popup
	self.open = true
	popup:layout()
	Sounds.play("dropdown_open")
end

function Dropdown:unload()
	self:close(true)
end

---@param e gui.MouseDownEvent
---@return boolean?
function Dropdown:onMouseDown(e)
	return e.button == 1 and self.effective_enabled
end

---@param e gui.MouseClickEvent
---@return boolean?
function Dropdown:onMouseClick(e)
	if e.button ~= 1 or not self.effective_enabled then return end
	self:openMenu()
	return true
end

---@param dt number
function Dropdown:update(dt)
	if not self.effective_enabled then self:close(true) end
	local hover = self.effective_enabled and self.mouse_over and 1 or 0
	local press = self.effective_enabled and self.pressed and self.mouse_over and 1 or 0
	local open = self.open and 1 or 0
	if self.hover.target ~= hover then
		self.hover:set(hover)
		if hover == 1 then Sounds.play("hover") end
	end
	if self.press.target ~= press then self.press:set(press) end
	if self.lamp.target ~= open then self.lamp:set(open) end
	self.hover:update(dt)
	self.press:update(dt)
	self.lamp:update(dt)
end

function Dropdown:draw()
	if self.width <= 0 or self.height <= 0 then return end
	local style = styles[self.variant]
	local scale = self.height / HEIGHT
	local width, height = self.width, self.height
	local hover, open, press = self.hover:get(), self.lamp:get(), self.press:get()
	local opacity = self.effective_enabled and 1 or 0.42
	local hot = hover * (1 - open)
	local strips, sprites = Atlas.strips, Atlas.sprites
	local s = scale
	lg.push("transform")
	lg.translate(0, 1.5 * s * press)
	if hot > 0 then
		Painter.setColorTable(style.color)
		Painter.setOpacity(opacity * hot)
		drawStrip(strips.dropdown_hot_bloom, -24 * s, -24 * s, width + 48 * s, height + 48 * s)
	end
	if open > 0 then
		Painter.setColorTable(style.color)
		Painter.setOpacity(opacity * open)
		drawStrip(strips.dropdown_open_bloom, -28 * s, -28 * s, width + 56 * s, height + 56 * s)
	end
	Painter.setColorRgb(1, 1, 1)
	Painter.setOpacity(opacity)
	drawStrip(strips.dropdown_idle, -2 * s, -2 * s, width + 4 * s, height + 4 * s)
	if hot > 0 then
		Painter.setOpacity(opacity * hot)
		drawStrip(strips[style.hot], -2 * s, -2 * s, width + 4 * s, height + 4 * s)
	end
	if open > 0 then
		Painter.setOpacity(opacity * open)
		drawStrip(strips[style.open], -2 * s, -2 * s, width + 4 * s, height + 4 * s)
	end
	Painter.setOpacity(opacity)
	local left = math.min(40 * s, math.max(0, width - 6 * s) / 2)
	local right = math.min(38 * s, math.max(0, width - 6 * s) / 2)
	drawSprite(sprites.dropdown_left_bay, 3 * s, 3 * s, left + s, height - 6 * s)
	drawSprite(sprites.dropdown_right_bay, width - 3 * s - right, 3 * s, right, height - 6 * s)
	drawSprite(sprites.button_hairline, 9 * s, 6 * s, width - 18 * s, s)
	if open > 0 then
		local led_width = (width - 6 * s) * 0.76 * (0.35 + 0.65 * open)
		local x, y = (width - led_width) / 2, height - 6 * s
		local sx, sy, sw, sh = Painter.addScissor(3 * s, 3 * s, width - 6 * s, height - 6 * s)
		Painter.setOpacity(opacity * open)
		Painter.setColorTable(style.color)
		drawStrip(strips.dropdown_bottom_bloom, x - 16 * s, y - 24 * s, led_width + 32 * s, 42 * s)
		Painter.setColorTable(style.bright)
		drawStrip(strips.dropdown_bottom_led, x, y, led_width, 3 * s)
		Painter.restoreScissor(sx, sy, sw, sh)
	end
	Painter.setOpacity(opacity)
	local muted, bright = Colors.ink_muted, style.bright
	local light = math.max(hover, open)
	Painter.setColorRgb(muted[1] + (bright[1] - muted[1]) * light,
		muted[2] + (bright[2] - muted[2]) * light, muted[3] + (bright[3] - muted[3]) * light)
	local icon = sprites["dropdown_icon_" .. self.icon]
	drawSprite(icon, 3 * s + left / 2 - 8 * s, height / 2 - 8 * s, 16 * s, 16 * s)
	local chev = sprites.dropdown_icon_chevron
	local r, g, b = muted[1] + (1 - muted[1]) * hover, muted[2] + (1 - muted[2]) * hover, muted[3] + (1 - muted[3]) * hover
	Painter.setColorRgb(r + (bright[1] - r) * open, g + (bright[2] - g) * open, b + (bright[3] - b) * open)
	chev:draw(width - 3 * s - right / 2, height / 2, math.pi * open,
		16 * s / chev.width, 16 * s / chev.height, chev.width / 2, chev.height / 2)
	Painter.setColorTable(Colors.ink_strong)
	local option = self.options[self.selected]
	local font_size = math.max(1, math.floor(14 * s + 0.5))
	local font = Text.font("Bold", font_size)
	local label_width = math.max(0, width - left - right - 34 * s)
	local key = label_width * Text.scale
	if self.label_index ~= self.selected or self.label_key ~= key then
		self.label_index, self.label_key = self.selected, key
		self.label_cache = fit(font, option and option.label or "", key)
	end
	Text.print("Bold", font_size, self.label_cache or "", left + 17 * s, (height - font:getHeight() / Text.scale) / 2 - 2 * s)
	lg.pop()
	Painter.setOpacity(1)
	Painter.setColorRgb(1, 1, 1)
end

---@param owner ui.views.Dropdown
function Popup:new(owner)
	View.new(self)
	self.owner = owner
	self.handles_mouse_input = true
	self.scale = owner.height / HEIGHT
	self.age = 0
	self.initial_scroll = true
	self.closing = false
	self.rows, self.heights, self.labels, self.descriptions = {}, {}, {}, {}
	self.reveal = TweenValue({duration = 0.24, easing = ease, target = 1})
	self.fade = TweenValue({duration = 0.16, easing = "outCubic", target = 1})
	self.slide = TweenValue({duration = 0.17, easing = ease})
	self.slide_height = TweenValue({duration = 0.17, easing = ease})
	local s = self.scale
	local y = 6 * s
	for i, option in ipairs(owner.options) do
		local height = (option.description and 50 or 40) * s
		self.rows[i], self.heights[i] = y, height
		y = y + height + 2 * s
	end
	self.total_height = y + 4 * s
	self.active = owner.selected
	self.slide:snap(self.rows[self.active] or 0)
	self.slide_height:snap(self.heights[self.active] or (40 * s))
	self.frame_sprite = nine(styles[owner.variant].tray)
	local screen = assert(owner.screen)
	self.window_width, self.window_height, self.ui_scale = screen.width, screen.height, screen.ui_scale
	local tray = View()
	self.tray = tray
	self:add(tray)
	tray:setDraw(function() self:drawTray() end)
	local scroll = ScrollView()
	self.scroll = scroll
	tray:add(scroll)
	scroll.content.handles_mouse_input = true
	scroll.content:setDraw(function() self:drawRows() end)
	function scroll.content:onMouseDown(e)
		if e.button ~= 1 then return end
		local index = owner.popup and owner.popup:rowAt(e.x, e.y)
		if owner.popup then owner.popup.pressed_index = index or nil end
		return index ~= nil
	end
	function scroll.content:onMouseUp(e)
		if e.button == 1 and owner.popup then owner.popup.pressed_index = nil end
	end
	function scroll.content:onMouseClick(e)
		local popup = owner.popup
		if e.button ~= 1 or not popup or popup.closing then return end
		local index = popup:rowAt(e.x, e.y)
		if index and index == popup.pressed_index and not owner.options[index].disabled then
			Sounds.play("click")
			if index ~= owner.selected then
				owner:setSelected(index)
				if owner.on_change then owner.on_change(index) end
			end
			popup:close()
		end
		return true
	end
end

function Popup:layout()
	local screen = self.owner.screen
	if not screen then self:close(true); return end
	local host, owner, s = self.owner.host, self.owner, self.scale
	local x, y = host.world_transform:inverseTransformPoint(owner.world_transform:transformPoint(0, 0))
	if self.anchor_x == x and self.anchor_y == y and self.anchor_width == owner.width and self.anchor_height == owner.height
		and self.width == host.width and self.height == host.height then return end
	self.anchor_x, self.anchor_y, self.anchor_width, self.anchor_height = x, y, owner.width, owner.height
	local width = math.min(owner.width, host.width - 16 * s)
	local desired = math.min(self.total_height + 6 * s, 286 * s)
	local down, above = host.height - y - owner.height - 16 * s, y - 16 * s
	self.up = down < desired and above > down
	local height = math.min(desired, self.up and above or down)
	if height < 46 * s or width < 40 * s then self:close(true); return end
	x = math.max(8 * s, math.min(x, host.width - width - 8 * s))
	self.tray_x = x
	self.tray_y = self.up and y - 8 * s - height or y + owner.height + 8 * s
	self.tray:setPivot(0.5, self.up and 1 or 0)
	if self.width == host.width and self.height == host.height and self.tray.width == width and self.tray.height == height then return end
	self:setRect(0, 0, host.width, host.height)
	self.tray:setRect(0, 0, width, height)
	self.scroll:setRect(3 * s, 3 * s, width - 6 * s, height - 6 * s)
	self.scroll.content:setRect(0, 0, width - 6 * s, self.total_height)
	if self.initial_scroll then
		self.initial_scroll = false
		local bottom = (self.rows[owner.selected] or 0) + (self.heights[owner.selected] or 0)
		self.scroll:scrollTo(math.max(0, bottom + 6 * s - self.scroll.height), true)
	end
end

---@param x number
---@param y number
---@return integer?
function Popup:rowAt(x, y)
	local progress = self.reveal:get()
	if self.closing or progress < 0.5 or not self.scroll:isPointerOver(x, y) then return end
	local _, tray_y = self.tray.world_transform:inverseTransformPoint(x, y)
	if (self.up and tray_y < self.tray.height * (1 - progress))
		or (not self.up and tray_y > self.tray.height * progress) then return end
	local lx, ly = self.scroll.content.world_transform:inverseTransformPoint(x, y)
	if lx < 6 * self.scale or lx > self.scroll.content.width - 6 * self.scale then return end
	for i, top in ipairs(self.rows) do
		if ly >= top and ly < top + self.heights[i] then return i end
	end
end

---@param immediate boolean?
function Popup:close(immediate)
	self.owner.open = false
	if immediate then
		if self.owner.popup == self then self.owner.popup = nil end
		if self.parent then self.parent:remove(self) end
		return
	end
	if self.closing then return end
	self.closing = true
	self.reveal.duration = 0.15
	self.reveal:set(0)
	self.fade.duration = 0.12
	self.fade:set(0)
	self.scroll:setEnabled(false)
end

---@param e gui.MouseDownEvent
---@return boolean?
function Popup:onMouseDown(e)
	if e.button ~= 1 then return end
	self.next_dropdown = nil
	if self.tray:isPointerOver(e.x, e.y) then return true end
	local inputs = self.screen and self.screen.inputs
	if inputs then
		for _, view in ipairs(inputs.mouse_hits) do
			if Dropdown * view and view ~= self.owner then
				---@cast view ui.views.Dropdown
				self.next_dropdown = view
				return true
			end
		end
	end
	self:close()
	return true
end

---@param e gui.MouseClickEvent
---@return boolean?
function Popup:onMouseClick(e)
	local next_dropdown = self.next_dropdown
	if e.button == 1 and next_dropdown and next_dropdown:isPointerOver(e.x, e.y) then
		self:close(true)
		next_dropdown:openMenu()
		return true
	end
end

---@param e gui.MouseUpEvent
function Popup:onMouseUp(e)
	if e.button == 1 then self.next_dropdown = nil end
end

---@param e gui.ScrollEvent
---@return boolean?
function Popup:onScroll(e)
	if self.tray:isPointerOver(e.x, e.y) then return true end
	if e.direction_y ~= 0 then self:close(true) end
	return false
end

---@param dt number
function Popup:update(dt)
	local owner = self.owner
	local screen = owner.screen
	if not screen or screen ~= self.screen or not owner.present or not owner.effective_visible or not owner.effective_enabled
		or owner.cull_mask ~= 0 or owner.height / HEIGHT ~= self.scale or screen.width ~= self.window_width or screen.height ~= self.window_height or screen.ui_scale ~= self.ui_scale
	then
		self:close(true)
		return
	end
	if not self.closing then self:layout() end
	if not self.parent then return end
	self.age = self.age + dt
	self.reveal:update(dt)
	self.fade:update(dt)
	local progress = self.reveal:get()
	if self.closing and progress == 0 then self:close(true); return end
	self.scroll:setEnabled(not self.closing and progress >= 0.5)
	self.tray:setOffset(self.tray_x, self.tray_y + (self.up and 8 or -8) * self.scale * (1 - progress))
	self.tray:setScale(1, 0.94 + 0.06 * progress)
	local inputs = screen.inputs
	local hovered = inputs and self:rowAt(inputs.mouse_x, inputs.mouse_y) or nil
	if hovered and owner.options[hovered].disabled then hovered = nil end
	if hovered and hovered ~= self.hover_index then Sounds.play("hover") end
	self.hover_index = hovered
	local active = hovered or owner.selected
	if active ~= self.active then
		self.active = active
		self.slide:set(self.rows[active] or 0)
		self.slide_height:set(self.heights[active] or (40 * self.scale))
	end
	self.slide:update(dt)
	self.slide_height:update(dt)
end

function Popup:drawTray()
	local s, width, height = self.scale, self.tray.width, self.tray.height
	local progress = self.reveal:get()
	if progress <= 0 then return end
	local fade = self.fade:get()
	local top = progress < 1 and self.up and height * (1 - progress) or -2 * s
	local bottom = (progress < 1 and not self.up) and height * progress or height + 2 * s
	local x, y, w, h = Painter.addScissor(-2 * s, top, width + 4 * s, bottom - top)
	Painter.setOpacity(fade)
	Painter.setColorRgb(1, 1, 1)
	drawNine(self.frame_sprite, -2 * s, -2 * s, width + 4 * s, height + 4 * s, s)
	local light = ease(math.min(1, math.max(0, (self.age - 0.04) / 0.28)))
	if light > 0 then
		local light_width = math.max(0, width - 26 * s) * light
		Painter.setOpacity(fade * light)
		Painter.setColorTable(styles[self.owner.variant].bright)
		drawSprite(Atlas.sprites.dropdown_top_light, (width - light_width) / 2, 3 * s, light_width, 12 * s)
	end
	Painter.restoreScissor(x, y, w, h)
	Painter.setOpacity(1)
	Painter.setColorRgb(1, 1, 1)
end

function Popup:drawRows()
	local s, owner = self.scale, self.owner
	local progress = self.reveal:get()
	if progress <= 0 then return end
	local width = self.scroll.content.width
	local scroll = self.scroll.scroll_current + self.scroll.overscroll
	local top = self.up and self.tray.height * (1 - progress) or 0
	local clip_x, clip_y, clip_w, clip_h = Painter.addScissor(0, scroll + top - 3 * s, width, self.tray.height * progress)
	local style = styles[owner.variant]
	local fade = self.fade:get()
	local glider_y, glider_height = self.slide:get(), self.slide_height:get()
	Painter.setOpacity(fade)
	Painter.setColorTable(style.color)
	drawStrip(Atlas.strips.dropdown_glider_bloom, -4 * s, glider_y - 10 * s, width + 8 * s, glider_height + 20 * s)
	Painter.setColorRgb(1, 1, 1)
	drawStrip(Atlas.strips[style.glider], 4 * s, glider_y - 2 * s, width - 8 * s, glider_height + 4 * s)
	local font_size = math.max(1, math.floor(14 * s + 0.5))
	local desc_size = math.max(1, math.floor(12 * s + 0.5))
	local label_font = Text.font("Bold", font_size)
	local desc_font = Text.font("Medium", desc_size)
	---@type number
	local label_height = label_font:getHeight() / Text.scale
	---@type number
	local desc_height = desc_font:getHeight() / Text.scale
	local available = math.max(0, width - 68 * s) * Text.scale
	if self.measured_width ~= available or self.measured_selection ~= owner.selected then
		self.measured_width, self.measured_selection = available, owner.selected
		for i, option in ipairs(owner.options) do
			self.labels[i] = fit(label_font, option.label, available)
			self.descriptions[i] = fit(desc_font, option.description or "", available)
		end
	end
	local sprites = Atlas.sprites
	for i, option in ipairs(owner.options) do
		local y, height = self.rows[i], self.heights[i]
		if y + height >= scroll and y <= scroll + self.scroll.height then
			local appear = ease(math.min(1, math.max(0, (self.age - math.min(5, i - 1) * 0.018) / 0.18)))
			y = y - 5 * s * (1 - appear)
			local selected = i == owner.selected
			local active = i == self.active
			Painter.setOpacity(fade * appear * (option.disabled and 0.38 or 1))
			if selected then
				Painter.setColorTable(style.color)
				local bloom = sprites.dropdown_pip_bloom
				drawSprite(bloom, 19 * s - bloom.width * s / 4, y + height / 2 - bloom.height * s / 4, bloom.width * s / 2, bloom.height * s / 2)
			end
			if selected then
				Painter.setColorTable(style.bright)
			elseif active then
				Painter.setColorRgb(style.color[1] * 0.55 + 0.099, style.color[2] * 0.55 + 0.092, style.color[3] * 0.55 + 0.139)
			else
				Painter.setColorRgb(56 / 255, 52 / 255, 79 / 255)
			end
			drawSprite(sprites.dropdown_pip, 17 * s, y + (height - (selected and 20 or 16) * s) / 2, 4 * s, (selected and 20 or 16) * s)
			Painter.setColorTable((selected or active) and Colors.ink_strong or Colors.ink_soft)
			-- Native text stays the same raster size during the tray's visual animation.
			local face = selected and "Bold" or "Medium"
			---@type number
			local block_height = label_height + (option.description and (desc_height + 2 * s) or 0)
			---@type number
			local label_y = y + (height - block_height) / 2
			Text.print(face, font_size, self.labels[i], 32 * s, label_y)
			if option.description then
				Painter.setColorTable(Colors.ink_muted)
				Text.print("Medium", desc_size, self.descriptions[i], 32 * s, label_y + label_height + 2 * s)
			end
			if selected then
				Painter.setColorTable(style.bright)
				drawSprite(sprites.button_icon_check, width - 35 * s, y + height / 2 - 8 * s, 16 * s, 16 * s)
			end
		end
	end
	Painter.restoreScissor(clip_x, clip_y, clip_w, clip_h)
	Painter.setOpacity(1)
	Painter.setColorRgb(1, 1, 1)
end

return Dropdown
