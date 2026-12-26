local View = require("gui.View")
local FlowContainer = require("gui.layout.FlowContainer")
local Painter = require("gui.Painter")
local Colors = require("ui.Colors")
local Resources = require("ui.Resources")
local Label = require("ui.views.Label")
local ModifierModel = require("sphere.models.ModifierModel")
local erfunc = require("chart.scoring.erfunc")

local lg = love.graphics

local ROW_HEIGHT = 72
local ROW_GAP = 6
local PAGE_SIZE = 5
local ACCENT_COLOR = {0x96 / 255, 0xDC / 255, 0x2E / 255, 1}
local ACCURACY_COLOR = {0xF5 / 255, 0xC8 / 255, 0x42 / 255, 1}
local SORT_COLUMNS = {
	overall = "rating_rizu",
	speed = "rating_speed",
	stamina = "rating_stamina",
	jacks = "rating_jacks",
	technical = "rating_technical",
}

---@class ui.views.ProfileScoreList.Button : gui.View
---@operator call: ui.views.ProfileScoreList.Button
local Button = View + {}

---@param text string
---@param on_click fun(value: string?)
---@param value string?
function Button:new(text, on_click, value)
	View.new(self)
	self.draw_enabled = true
	self.text = text
	self.on_click = on_click
	self.value = value
	self.selected = false
	self.handles_mouse_input = true
	self.font = Resources.getFont("bold", 16)
	self:setSize(math.max(46, self.font:getWidth(text) + 26), 32)
	self:setDraw(function(view)
		if self.draw_enabled == false then return end
		Painter.setColorTable(self.selected and ACCENT_COLOR or {1, 1, 1, 0.12})
		lg.rectangle("fill", 0, 0, view.width, view.height)
		Painter.setColorTable(self.selected and Colors.background or Colors.text)
		lg.setFont(self.font)
		local tw = self.font:getWidth(self.text)
		local th = self.font:getHeight()
		lg.print(self.text, (view.width - tw) / 2, (view.height - th) / 2)
	end)
end

---@param selected boolean
function Button:setSelected(selected)
	self.selected = selected
end

function Button:onMouseDown(e)
	if e.button ~= 1 then return end
	if self.on_click then self.on_click(self.value) end
	return true
end

local ProfileScoreList = FlowContainer + {}

function ProfileScoreList:new(scores, localization)
	FlowContainer.new(self, {direction = "column", gap = 12, align = 0.5})
	self.scores = scores
	self.localization = localization
	self.items = {}
	self.page = 1
	self.max_page = 1
	self.total = 0
	self.sort_key = "overall"
	self.mode = "top"
	self.shown = true
	self.inputmode = nil
	self.font_title = Resources.getFont("bold", 20)
	self.font_sub = Resources.getFont("regular", 14)
	self.font_value = Resources.getFont("bold", 20)

	local sort_row = self:add(FlowContainer({direction = "row", gap = 8, align = 0.5}))
	self.sort_buttons = {}
	for _, key in ipairs({"overall", "speed", "stamina", "jacks", "technical"}) do
		local label
		if key == "overall" then
			label = "OVERALL"
		else
			label = localization:get("main_menu.profile_" .. key):upper()
		end
		local button = sort_row:add(Button(label, function() self:setSort(key) end, key))
		self.sort_buttons[#self.sort_buttons + 1] = button
	end
	sort_row:add(View():setSize(24, 1))
	self.mode_buttons = {} ---@type ui.views.ProfileScoreList.Button[]
	local modes = {"top", "recent"} ---@type rizu.api.Scores.ProfileMode[]
	for _, key in ipairs(modes) do
		local label = key == "top" and "TOP" or "RECENT"
		local button = Button(label, function() self:setMode(key) end, key)
		sort_row:add(button)
		self.mode_buttons[#self.mode_buttons + 1] = button
	end
	sort_row:fitContent()

	local page_row = self:add(FlowContainer({direction = "row", gap = 12, align = 0.5}))
	self.first_button = page_row:add(Button("<<", function() self:setPage(1) end))
	self.prev_button = page_row:add(Button("<", function() self:setPage(self.page - 1) end))
	self.page_label = page_row:add(Label({font_name = "bold", font_size = 16, text = "PAGE 1 / 1", color = Colors.muted}))
	self.next_button = page_row:add(Button(">", function() self:setPage(self.page + 1) end))
	self.last_button = page_row:add(Button(">>", function() self:setPage(self.max_page or 1) end))
	page_row:fitContent()

	self.rows_view = self:add(View())
	self.rows_view:setSize(1000, PAGE_SIZE * (ROW_HEIGHT + ROW_GAP))
	self.rows_view:setDraw(function(view) self:drawRows(view) end)
	self:fitContent()
	self:updateSortButtons()
	self:updateModeButtons()
end

function ProfileScoreList:updateSortButtons()
	for _, button in ipairs(self.sort_buttons) do
		button:setSelected(button.value == self.sort_key)
	end
end

function ProfileScoreList:updateModeButtons()
	for _, button in ipairs(self.mode_buttons) do
		button:setSelected(button.value == self.mode)
	end
end

---@param mode rizu.api.Scores.ProfileMode
function ProfileScoreList:setMode(mode)
	if self.mode == mode then return end
	self.mode = mode
	self.page = 1
	self:updateModeButtons()
	self:refresh()
end

function ProfileScoreList:setInputmode(inputmode)
	self.inputmode = inputmode
	self.page = 1
	self:refresh()
end

function ProfileScoreList:setSort(key)
	self.sort_key = key
	self.page = 1
	self:updateSortButtons()
	self:refresh()
end

function ProfileScoreList:setPage(page)
	local next_page = math.max(1, math.min(page, self.max_page or 1))
	if next_page == self.page then return end
	self.page = next_page
	self:refresh()
end

function ProfileScoreList:clear()
	self.items = {}
	self.total = 0
	self.page = 1
	self.max_page = 1
	self.page_label:setText("PAGE 1 / 1")
end

function ProfileScoreList:refresh()
	if not self.inputmode then return end
	self.scores:getLocalProfileScores(self.inputmode, self.sort_key, self.page, PAGE_SIZE, function(result, err)
		if err or not result then return end
		self.items = result.items or {}
		self.total = result.total or 0
		self.page = result.page or 1
		self.max_page = result.max_page or 1
		self:updatePageLabel()
	end, self.mode)
end

local function printRight(text, font, x_right, y, color)
	Painter.setColorTable(color)
	lg.setFont(font)
	lg.print(text, x_right - font:getWidth(text), y)
end

function ProfileScoreList:updatePageLabel()
	self.page_label:setText(("PAGE %d / %d"):format(self.page, self.max_page))
end

function ProfileScoreList:setVisible(visible)
	self.shown = visible
	for _, button in ipairs(self.sort_buttons) do
		button.draw_enabled = visible
		button.handles_mouse_input = visible
	end
	for _, button in ipairs(self.mode_buttons) do
		button.draw_enabled = visible
		button.handles_mouse_input = visible
	end
	self.first_button.draw_enabled = visible
	self.first_button.handles_mouse_input = visible
	self.prev_button.draw_enabled = visible
	self.prev_button.handles_mouse_input = visible
	self.next_button.draw_enabled = visible
	self.next_button.handles_mouse_input = visible
	self.last_button.draw_enabled = visible
	self.last_button.handles_mouse_input = visible
	if visible then
		self:updatePageLabel()
	else
		self.page_label:setText("")
	end
end

function ProfileScoreList:drawRows(view)
	if not self.shown then return end
	if #self.items == 0 then
		Painter.setColorTable(Colors.muted)
		lg.setFont(self.font_sub)
		lg.print("No scores", 16, 16)
		return
	end
	local column = SORT_COLUMNS[self.sort_key] or "rating_rizu"
	for i, cp in ipairs(self.items) do
		local y = (i - 1) * (ROW_HEIGHT + ROW_GAP)
		Painter.setColorTable({1, 1, 1, 0.07})
		lg.rectangle("fill", 0, y, view.width, ROW_HEIGHT)
		Painter.setColorTable({1, 1, 1, 0.12})
		lg.rectangle("line", 0, y, view.width, ROW_HEIGHT)

		local title = cp.title or cp.hash or "?"
		Painter.setColorTable(Colors.text)
		lg.setFont(self.font_title)
		lg.print(title, 16, y + 8)

		local parts = {}
		if cp.artist and cp.artist ~= "" then table.insert(parts, cp.artist) end
		if cp.chart_name and cp.chart_name ~= "" then table.insert(parts, cp.chart_name) end
		if cp.rate and cp.rate ~= 1 then table.insert(parts, ("%.2fx"):format(cp.rate)) end
		local mods = ModifierModel:getString(cp.modifiers or {})
		if mods ~= "" then table.insert(parts, mods) end
		Painter.setColorTable(Colors.muted)
		lg.setFont(self.font_sub)
		lg.print(table.concat(parts, " • "), 16, y + 38)

		local acc = cp.accuracy
		local norm_acc = (acc and acc > 0) and erfunc.erf(0.032 / (acc * math.sqrt(2))) or 0
		local accuracy = norm_acc * 100
		local accuracy_text = ("%.2f%%"):format(accuracy)
		local rating = cp[column] or 0
		local rating_text = ("%.2f"):format(rating)

		local acc_w = self.font_value:getWidth(accuracy_text)
		local acc_x_right = view.width - 16
		local rating_x_right = acc_x_right - acc_w - 40
		printRight(rating_text, self.font_value, rating_x_right, y + 8, ACCENT_COLOR)
		printRight(accuracy_text, self.font_value, acc_x_right, y + 8, ACCURACY_COLOR)
	end
end

return ProfileScoreList
