local Text = require("ui2.Text")
local Stub = require("ui2.screens.Stub")
local View = require("gui.View")
local Layout = require("gui.layout.Layout")
local Painter = require("gui.Painter")

---@class ui2.screens.MainMenu : ui2.screens.Stub
---@operator call: ui2.screens.MainMenu
---@field selected integer
---@field destinations ui2.screens.Stub[]
local MainMenu = Stub + {}

MainMenu.title = "Main menu"

---@param ui ui2.UserInterface
function MainMenu:new(ui)
	Stub.new(self, ui)
	self.selected = 1
	self.destinations = {
		ui.song_select, ui.chart_loading, ui.gameplay, ui.result, ui.local_result, ui.editor, ui.music_player,
		ui.lobby_list, ui.lobby, ui.dlc, ui.locations, ui.welcome, ui.test_screen,
	}
	local help = Text.newBatch("Medium", 25, function(batch)
		batch:add("Arrow keys to select", 120, 854)
		batch:add("Enter to open    /    Esc to quit", 120, 898)
	end)
	self.root:setDraw(function()
		Painter.setColorRgb(0.98, 0.48, 0.64)
		Text.print("Bold", 116, "rizu", 112, 90)
		Painter.setColorRgb(0.96, 0.97, 1)
		Text.print("Bold", 52, self.title, 120, 263)
		Painter.setColorRgb(0.65, 0.68, 0.76)
		help:draw()
	end)
	local columns = Layout.split("row", {x = 640, y = 132, width = 1160, height = 816}, {"*", "*"}, 24)
	for i, screen in ipairs(self.destinations) do
		local column = columns[i <= 7 and 1 or 2]
		local button = self.root:add(View():setRect(column.x, column.y + (i - 1) % 7 * 120, column.width, 96))
		button.handles_mouse_input = true
		local number = ("%02d"):format(i)
		button:setDraw(function()
			local selected = self.selected == i
			if selected then Painter.setColorRgb(0.98, 0.48, 0.64) else Painter.setColorRgb(0.115, 0.125, 0.16) end
			love.graphics.rectangle("fill", 0, 0, button.width, button.height, 14)
			if selected then Painter.setColorRgb(0.22, 0.075, 0.13) else Painter.setColorRgb(0.65, 0.68, 0.76) end
			Text.print("Medium", 22, number, 32, 35)
			if not selected then Painter.setColorRgb(0.96, 0.97, 1) end
			Text.printf("Medium", 32, screen.title, 98, 29, button.width - 120)
		end)
		function button:onHover() ui.main_menu.selected = i end
		function button:onMouseDown(e) return e.button == 1 end
		function button:onMouseClick(e)
			if e.button == 1 then return ui:setScreen(screen) end
		end
	end
end

---@param event {name: string, time: number, [integer]: any}
---@return boolean?
function MainMenu:receive(event)
	if event.name ~= "keypressed" then return end
	local key = event[1]
	if key == "escape" then
		love.event.quit()
	elseif key == "return" or key == "kpenter" then
		self.ui:setScreen(self.destinations[self.selected])
	elseif key == "left" or key == "right" then
		self.selected = self.selected > 7 and self.selected - 7 or math.min(self.selected + 7, #self.destinations)
	elseif key == "up" or key == "down" then
		local first = self.selected <= 7 and 1 or 8
		local count = first == 1 and 7 or #self.destinations - 7
		self.selected = first + (self.selected - first + (key == "down" and 1 or -1)) % count
	else
		return
	end
	return true
end

return MainMenu
