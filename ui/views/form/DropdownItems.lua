local Colors = require("ui.Colors")
local Painter = require("gui.Painter")
local View = require("gui.View")

---@alias ui.views.form.DropdownFormat fun(value: any): string

---@class ui.views.form.DropdownItems : gui.View
---@operator call: ui.views.form.DropdownItems
---@field options any[]
---@field row_height number
---@field font love.Font
---@field chevron gui.Sprite
---@field selected_index integer?
---@field focused_display_index integer?
---@field on_select fun(value: any, index: integer)
---@field dropdown ui.views.form.Dropdown
---@field body_y number
---@field first integer
---@field rows integer
---@field drag_offset number?
local DropdownItems = View + {}

local BODY_Y = 25
local MAX_ROWS = 9
local BAR_WIDTH = 10

---@param dropdown ui.views.form.Dropdown
---@param options any[]
---@param width number
---@param row_height number
---@param on_select fun(value: any, index: integer)
function DropdownItems:new(dropdown, options, width, row_height, on_select)
	View.new(self)
	self.dropdown = dropdown
	self.options = options
	self.row_height = row_height
	self.on_select = on_select
	self.font = dropdown.font
	self.chevron = dropdown.chevron
	self.selected_index = nil
	self.focused_display_index = nil
	self.body_y = dropdown.popup_label and BODY_Y or 0
	self.handles_mouse_input = true
	self.first = 1
	self.rows = math.min(MAX_ROWS, #options)
	self:setSize(width, self.body_y + row_height * self.rows)
	self:setLayoutIgnore(true)
end

function DropdownItems:open()
	local container = self.dropdown.popup_container
	---@type number, number
	local x, y = self.offset_min[1], self.offset_min[2]
	local above = y + self.row_height
	local below = container.height - y - self.body_y
	local upward = below < self.rows * self.row_height and above > below
	local available = upward and above or below
	self.rows = math.min(self.rows, math.max(1, math.floor(available / self.row_height)))
	local height = self.body_y + self.rows * self.row_height
	local top = upward and (above + self.body_y - height) or y
	self:anchorFixed(x, math.max(0, math.min(top, container.height - height)), self:getAuthoredWidth(), height)
	local body = height - self.body_y
	self.thumb_height = math.max(12, body * self.rows / #self.options)
	self.thumb_step = (body - self.thumb_height) / math.max(1, #self.options - self.rows)
	self.focused_display_index = 1
	self:setOffset(0, upward and 6 or -6):moveToY(0, 0.14, "OutCubic")
	self:setOpacity(0):fadeIn(0.14, "OutCubic")
end

function DropdownItems:close()
	self.focused_display_index = nil
	self:setEnabled(false)
	if self.parent then
		self.parent:remove(self)
	end
end

---@param value any
function DropdownItems:setValue(value)
	self.selected_index = nil
	for i, option in ipairs(self.options) do
		if option == value then
			self.selected_index = i
			return
		end
	end
end

---@param display_index integer
---@return any value
---@return integer option_index
function DropdownItems:getDisplayOption(display_index)
	local selected_index = self.selected_index
	if not selected_index then
		return self.options[display_index], display_index
	end
	if display_index == 1 then
		return self.options[selected_index], selected_index
	end
	local option_index = display_index - 1
	if option_index >= selected_index then
		option_index = option_index + 1
	end
	return self.options[option_index], option_index
end

---@param display_index integer
function DropdownItems:focusDisplayIndex(display_index)
	if #self.options == 0 then
		self.focused_display_index = nil
		return
	end
	local index = ((display_index - 1) % #self.options) + 1
	self.focused_display_index = index
	self.first = math.max(index - self.rows + 1, math.min(self.first, index))
end

---@param offset integer
---@return boolean moved
function DropdownItems:moveFocus(offset)
	self:focusDisplayIndex((self.focused_display_index or 1) + offset)
	return true
end

---@param mouse_x number
---@param mouse_y number
---@return integer?
function DropdownItems:indexAt(mouse_x, mouse_y)
	local x, y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local width = self.width - (self.rows < #self.options and BAR_WIDTH or 0)
	if x < 0 or x >= width or y < self.body_y or y >= self.height then return end
	return self.first + math.floor((y - self.body_y) / self.row_height)
end

---@param mouse_x number
---@param mouse_y number
---@return boolean focused
function DropdownItems:focusMousePosition(mouse_x, mouse_y)
	local index = self:indexAt(mouse_x, mouse_y)
	if not index then return false end
	self:focusDisplayIndex(index)
	return true
end

---@param first integer
function DropdownItems:scrollTo(first)
	self.first = math.max(1, math.min(first, #self.options - self.rows + 1))
	local last = self.first + self.rows - 1
	self.focused_display_index = math.max(self.first, math.min(self.focused_display_index or self.first, last))
end

---@param e gui.ScrollEvent
---@return boolean
function DropdownItems:onScroll(e)
	if e.direction_y ~= 0 then
		self.dropdown:disableFormNavigation()
		local steps = math.max(1, math.floor(math.abs(e.direction_y) * 3 + 0.5))
		self:scrollTo(self.first + (e.direction_y > 0 and -steps or steps))
		self:focusMousePosition(e.x, e.y)
	end
	return true
end

---@return boolean selected
function DropdownItems:selectFocused()
	local display_index = self.focused_display_index
	if not display_index then
		return false
	end
	local value, option_index = self:getDisplayOption(display_index)
	self.on_select(value, option_index)
	return true
end

---@param e gui.MouseDownEvent
---@return boolean? handled
function DropdownItems:onMouseDown(e)
	if e.button ~= 1 then
		return
	end
	self.dropdown:disableFormNavigation()
	self.drag_offset = nil
	if self:focusMousePosition(e.x, e.y) then
		self:selectFocused()
	elseif self.rows < #self.options then
		local x, y = self.world_transform:inverseTransformPoint(e.x, e.y)
		if x >= self.width - BAR_WIDTH and y >= self.body_y then
			local offset = y - self.body_y - (self.first - 1) * self.thumb_step
			if offset < 0 or offset > self.thumb_height then offset = self.thumb_height / 2 end
			self.drag_offset = offset
			self:scrollBarTo(y)
		end
	end
	return true
end

---@param y number
function DropdownItems:scrollBarTo(y)
	if not self.drag_offset then return end
	local offset = y - self.body_y - self.drag_offset
	self:scrollTo(1 + math.floor(offset / self.thumb_step + 0.5))
end

---@param e gui.DragStartEvent|gui.DragEvent
---@return boolean?
function DropdownItems:onDrag(e)
	if e.button == 1 and self.drag_offset then
		local _, y = self.world_transform:inverseTransformPoint(e.x, e.y)
		self:scrollBarTo(y)
		return true
	end
end

DropdownItems.onDragStart = DropdownItems.onDrag

function DropdownItems:draw()
	Painter.snapToPixel()
	local lg = love.graphics
	local hover_index = not self.dropdown.form and self.mouse_over and self:indexAt(love.mouse.getPosition())
	local scrollable = self.rows < #self.options
	local right = self.width - (scrollable and BAR_WIDTH or 0)
	local chevron_x = right - 10 - 16
	local body_height = self.height - self.body_y

	Painter.setColorTable(Colors.background)
	lg.rectangle("fill", 0, self.body_y, self.width, body_height, 8, 8)
	lg.setFont(self.font)
	Painter.setColorTable(Colors.text)
	if self.dropdown.popup_label then
		lg.print(self.dropdown.label_text, 0, 0)
	end
	for display_index = self.first, self.first + self.rows - 1 do
		local value = self:getDisplayOption(display_index)
		local y = self.body_y + (display_index - self.first) * self.row_height
		if display_index == (hover_index or self.focused_display_index) then
			Painter.setColorTable(Colors.surface_raised)
			lg.rectangle("fill", 1, y, self.width - 1, self.row_height)
		end
		Painter.setColorTable(Colors.text)
		local text = self.dropdown:getDisplayText(value, display_index == self.first and chevron_x or right)
		lg.print(text, self.dropdown.text_x, y + math.floor((self.row_height - self.font:getHeight()) / 2))
	end

	Painter.setColorTable(Colors.text)
	local scale = 16 / self.chevron:getWidth()
	self.chevron:draw(chevron_x + 16, self.body_y + self.row_height / 2 + 8, math.pi, scale, scale)
	if scrollable then
		local top = self.body_y + (self.first - 1) * self.thumb_step
		Painter.setColorTable(Colors.muted)
		lg.rectangle("fill", right + 2, top, 4, self.thumb_height, 2, 2)
	end
	lg.setLineWidth(2)
	Painter.setColorTable(Colors.outline)
	lg.rectangle("line", 0, self.body_y, self.width, body_height, 8, 8)
end

return DropdownItems
