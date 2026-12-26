local Text = require("ui2.Text")
local Screen = require("gui.Screen")
local Painter = require("gui.Painter")

---@class ui2.screens.Stub : gui.Screen
---@operator call: ui2.screens.Stub
---@field ui ui2.UserInterface
---@field title string
local Stub = Screen + {}

---@param ui ui2.UserInterface
function Stub:new(ui)
	Screen.new(self)
	self.ui = ui
	self.root:setDraw(function()
		Painter.setColorRgb(0.98, 0.48, 0.64)
		Text.print("Medium", 28, "RIZU    /    UI2", 120, 400)
		Painter.setColorRgb(0.96, 0.97, 1)
		Text.print("Bold", 96, self.title, 114, 454)
		Painter.setColorRgb(0.66, 0.7, 0.79)
		Text.print("Medium", 26, "Esc    /    Main menu", 120, 625)
	end)
end

---@param event {name: string, time: number, [integer]: any}
---@return boolean?
function Stub:receive(event)
	if event.name == "keypressed" and event[1] == "escape" then
		return self.ui:setScreen(self.ui.main_menu)
	end
end

return Stub
