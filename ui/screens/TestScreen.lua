local Text = require("ui.Text")
local Stub = require("ui.screens.Stub")
local Painter = require("gui.Painter")
local Policy = require("ui.Policy")
local Button = require("ui.views.Button")
local Colors = require("ui.Colors")

---@class ui.screens.TestScreen : ui.screens.Stub
---@operator call: ui.screens.TestScreen
---@field samples ui.Text.Batch[]
---@field buttons ui.Button[]
---@field last_action string
local TestScreen = Stub + {}

TestScreen.title = "Test screen"

---@param ui ui.UserInterface
function TestScreen:new(ui)
	Stub.new(self, ui)
	local viewport = ui.screen_manager.viewport
	local sizes = {10, 12, 14, 16, 20, 24, 32, 48}
	local info = Text.newBatch("Regular", 21, function(batch)
		local size = assert(viewport.gate.built)
		batch:add(("%d x %d pixels | DPI %.2f | viewport %.3fx | rebuilds %d"):format(
			size.width, size.height, size.dpi, Text.scale, viewport.rebuilds), 48, 108)
	end)
	local hints = Text.newBatch("Regular", 18, function(batch)
		batch:add("1920 x 1080 design space | Esc to return", 48, 146)
		batch:add("Resize the window. Black for 150 ms after the final resize event.", 48, 176)
	end)
	local labels = Text.newBatch("Medium", 14, function(batch)
		for i, n in ipairs(sizes) do
			batch:add(("%d design units / %d physical px"):format(n, Policy.font_size(n, Text.scale)),
				48, 234 + (i - 1) * 94)
		end
	end)
	self.samples = {}
	for i, n in ipairs(sizes) do
		self.samples[i] = Text.newBatch(i % 2 == 0 and "Bold" or "Regular", n, function(batch)
			batch:add("rizu  AaBbCc  0123456789  ilI|!", 48, 260 + (i - 1) * 94)
		end)
	end
	self.buttons = {}
	self.last_action = "—"
	local button_labels = {"Primary", "Secondary", "Danger", "Small"}
	---@type ui.Button.Variant[]
	local variants = {"primary", "secondary", "danger", "secondary"}
	for i, label in ipairs(button_labels) do
		local button = Button(label, variants[i], i == 4 and "small" or "normal", function()
			self.last_action = label
		end):place(1056 + (i - 1) % 3 * 188, 204 + math.floor((i - 1) / 3) * 62, 172, i == 2 and 54 or nil)
		self.buttons[i] = button
		self.root:add(button)
	end
	self.root:setDraw(function()
		Painter.setColorTable(Colors.ink_muted)
		info:draw()
		hints:draw()
		labels:draw()
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 48, "Pixel-native fonts", 48, 40)
		for _, batch in ipairs(self.samples) do batch:draw() end
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 36, "Buttons", 1056, 40)
		Painter.setColorTable(Colors.ink_muted)
		Text.print("Medium", 16, "Rizu style guide / dark reference", 1056, 98)
		Painter.setColorTable(Colors.ink_strong)

		Painter.setColorTable(Colors.ink_muted)
		Text.print("Medium", 16, "Tab / Shift+Tab · Enter or Space · Click to press", 1056, 345)
		Painter.setColorTable(Colors.cyan)
		Text.print("Medium", 20, "Last action: " .. self.last_action, 1056, 387)
	end)
end

---@param event {name: string, time: number, [integer]: any}
---@param modifiers gui.ModifierKeys?
---@return boolean?
function TestScreen:receive(event, modifiers)
	if event.name == "keypressed" and event[1] == "tab" and self.inputs then
		local index = 0
		for i, button in ipairs(self.buttons) do
			if self.inputs.keyboard_focus == button then index = i; break end
		end
		local step = modifiers and modifiers.shift and -1 or 1
		if index == 0 and step == -1 then index = 1 end
		for _ = 1, #self.buttons do
			index = (index - 1 + step) % #self.buttons + 1
			local button = self.buttons[index]
			if button.enabled then
				self.inputs:setKeyboardFocus(button, modifiers or {control = false, shift = false, alt = false, super = false})
				return true
			end
		end
		return true
	end
	return Stub.receive(self, event)
end

return TestScreen
