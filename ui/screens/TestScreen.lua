local Text = require("ui.Text")
local Stub = require("ui.screens.Stub")
local Painter = require("gui.Painter")
local Policy = require("ui.Policy")
local Button = require("ui.views.Button")
local Slider = require("ui.views.Slider")
local Switch = require("ui.views.Switch")
local Colors = require("ui.Colors")
local ScrollView = require("gui.ScrollView")

---@class ui.screens.TestScreen.SliderRow
---@field label string
---@field slider ui.Slider
---@field value_text string
---@field format fun(value: number): string
---@field accent gui.Color

---@class ui.screens.TestScreen : ui.screens.Stub
---@operator call: ui.screens.TestScreen
---@field samples ui.Text.Batch[]
---@field buttons ui.Button[]
---@field sliders ui.Slider[]
---@field switches ui.views.Switch[]
---@field scroll gui.ScrollView
---@field last_action string
local TestScreen = Stub + {}

TestScreen.title = "Test screen"

local LEFT = 300
local CONTENT_HEIGHT = 1870
local FONT_SAMPLES_Y = 1100
local SLIDER_Y = 458
local SLIDER_STEP = 92
local SLIDER_WIDTH = 620

---@param ui ui.UserInterface
function TestScreen:new(ui)
	Stub.new(self, ui)
	local viewport = ui.screen_manager.viewport
	self.root:setDraw(nil)
	local scroll = ScrollView()
	scroll:setRect(0, 0, Policy.width, Policy.height)
	scroll.content:setRect(0, 0, Policy.width, CONTENT_HEIGHT)
	self.scroll = scroll
	self.scroll.scroll_step = 128
	self.root:add(scroll)
	local content = scroll.content
	local sizes = {10, 12, 14, 16, 20, 24, 32, 48}
	local info = Text.newBatch("Regular", 21, function(batch)
		local size = assert(viewport.gate.built)
		batch:add(("%d x %d pixels | DPI %.2f | viewport %.3fx | rebuilds %d"):format(
			size.width, size.height, size.dpi, Text.scale, viewport.rebuilds), LEFT, 100)
	end)
	local hints = Text.newBatch("Regular", 18, function(batch)
		batch:add("Scroll or drag the page · Esc to return", LEFT, 144)
	end)
	local labels = Text.newBatch("Medium", 14, function(batch)
		for i, n in ipairs(sizes) do
			batch:add(("%d design units / %d physical px"):format(n, Policy.font_size(n, Text.scale)),
				LEFT, FONT_SAMPLES_Y + (i - 1) * 90)
		end
	end)
	self.samples = {}
	for i, n in ipairs(sizes) do
		self.samples[i] = Text.newBatch(i % 2 == 0 and "Bold" or "Regular", n, function(batch)
			batch:add("rizu  AaBbCc  0123456789  ilI|!", LEFT, FONT_SAMPLES_Y + 26 + (i - 1) * 90)
		end)
	end

	self.buttons, self.sliders = {}, {}
	self.last_action = "—"
	local x = LEFT
	---@param label string
	---@param variant ui.Button.Variant
	---@param width number
	---@param icon ui.Button.Icon?
	---@param small boolean?
	---@param action string?
	local function addButton(label, variant, width, icon, small, action)
		local button = Button(label, variant, small and "small" or "normal", function()
			self.last_action = action or label
		end, icon):place(x, small and 316 or 254, width)
		self.buttons[#self.buttons + 1] = button
		content:add(button)
		x = x + width + 14
	end
	addButton("Play Map", "primary", 138, "play")
	addButton("Rescan", "secondary", 128, "refresh")
	addButton("Download", "info", 147, "download")
	addButton("Favorite", "amber", 134, "star")
	addButton("Delete", "danger", 122, "trash")
	addButton("", "secondary", 44, "star", false, "Favorite")
	x = LEFT
	addButton("Reset Defaults", "danger", 144, "trash", true)
	addButton("Cancel", "secondary", 84, nil, true)
	addButton("Apply Changes", "primary", 147, "save", true)

	---@type ui.screens.TestScreen.SliderRow[]
	local rows = {}
	---@param label string
	---@param slider ui.Slider
	---@param format fun(value: number): string
	---@param accent gui.Color
	---@param height number?
	local function addSlider(label, slider, format, accent, height)
		local index = #rows + 1
		local row = {label = label, slider = slider, value_text = format(slider:getValue()), format = format, accent = accent}
		rows[index] = row
		slider.on_change = function(value) row.value_text = row.format(value) end
		slider:place(LEFT, SLIDER_Y + 28 + (index - 1) * SLIDER_STEP, SLIDER_WIDTH, height)
		self.sliders[index] = slider
		content:add(slider)
	end

	addSlider("Master volume", Slider(0, 1, 0.01, 0.72), function(n) return ("%d%%"):format(math.floor(n * 100 + 0.5)) end, Colors.accent)
	addSlider("Scroll speed", Slider(1, 40, 1, 28, nil, "info"), function(n) return ("%dx"):format(n) end, Colors.cyan, 46)
	addSlider("Background dim", Slider(0, 1, 0.01, 0.85, nil, "amber"), function(n) return ("%d%%"):format(math.floor(n * 100 + 0.5)) end, Colors.amber)

	self.switches = {
		Switch({
			{label = "4K", width = 56}, {label = "5K", width = 56},
			{label = "6K", width = 56}, {label = "7K", width = 56},
		}, 1, "primary"):place(LEFT, 882),
	}
	local key_count = self.switches[1]
	local quality = Switch({
		{label = "Low", width = 59}, {label = "Default", width = 82}, {label = "Custom", width = 84},
	}, 2, "info"):place(key_count.x + key_count.width + 32, 882)
	local leaderboard = Switch({
		{label = "Overall", width = 79}, {label = "Speed", width = 74}, {label = "Stamina", width = 88},
	}, 1, "amber"):place(quality.x + quality.width + 32, 882)
	self.switches[2], self.switches[3] = quality, leaderboard
	for _, switch in ipairs(self.switches) do
		content:add(switch)
	end

	content:setDraw(function()
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 42, "UI Test screen", LEFT, 40)
		Painter.setColorTable(Colors.ink_muted)
		info:draw()
		hints:draw()
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 32, "Buttons", LEFT, 206)
		Painter.setColorTable(Colors.cyan)
		Text.print("Medium", 20, "Last action: " .. self.last_action, LEFT, 364)
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 32, "Sliders", LEFT, 405)
		for i, row in ipairs(rows) do
			local y = SLIDER_Y + (i - 1) * SLIDER_STEP
			Painter.setColorTable(Colors.ink_strong)
			Text.print("Medium", 18, row.label, LEFT, y)
			Painter.setColorTable(row.slider:isActive() and row.accent or Colors.ink_strong)
			Text.printf("Bold", 18, row.value_text, LEFT, y, SLIDER_WIDTH, "right")
		end
		Painter.setColorTable(Colors.ink_muted)
		Text.print("Regular", 16, "Click the track or drag the grip", LEFT, 746)
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 32, "Sliding glassy switches", LEFT, 824)
		Text.print("Bold", 36, "Pixel-native fonts", LEFT, 1022)
		Painter.setColorTable(Colors.ink_muted)
		labels:draw()
		Painter.setColorTable(Colors.ink_strong)
		for _, batch in ipairs(self.samples) do batch:draw() end
	end)
end

return TestScreen
