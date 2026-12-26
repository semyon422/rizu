local Text = require("ui2.Text")
local Stub = require("ui2.screens.Stub")
local Painter = require("gui.Painter")
local Policy = require("ui2.Policy")

---@class ui2.screens.TestScreen : ui2.screens.Stub
---@operator call: ui2.screens.TestScreen
---@field samples ui2.Text.Batch[]
local TestScreen = Stub + {}

TestScreen.title = "Test screen"

---@param ui ui2.UserInterface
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
	self.root:setDraw(function()
		Painter.setColorRgb(0.64, 0.68, 0.76)
		info:draw()
		hints:draw()
		labels:draw()
		Painter.setColorRgb(0.96, 0.97, 1)
		Text.print("Bold", 48, "Pixel-native fonts", 48, 40)
		for _, batch in ipairs(self.samples) do batch:draw() end
	end)
end

return TestScreen
