local Text = require("ui.Text")
local Stub = require("ui.screens.Stub")
local Button = require("ui.views.Button")
local Sounds = require("ui.Sounds")
local Colors = require("ui.Colors")
local Layout = require("gui.layout.Layout")
local Painter = require("gui.Painter")

---@class ui.screens.MainMenu : ui.screens.Stub
---@operator call: ui.screens.MainMenu
---@field selected integer
---@field buttons ui.Button[]
---@field destinations ui.screens.Stub[]
local MainMenu = Stub + {}

MainMenu.title = "Main menu"

---@param ui ui.UserInterface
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
		Painter.setColorTable(Colors.accent)
		Text.print("Bold", 116, "rizu", 112, 90)
		Painter.setColorTable(Colors.ink_strong)
		Text.print("Bold", 52, self.title, 120, 263)
		Painter.setColorTable(Colors.ink_muted)
		help:draw()
	end)
	self.buttons = {}
	local columns = Layout.split("row", {x = 640, y = 144, width = 1160, height = 816}, {"*", "*"}, 24)
	for i, screen in ipairs(self.destinations) do
		local column = columns[i <= 7 and 1 or 2]
		local button = Button(("%02d    %s"):format(i, screen.title), "secondary", "normal", function()
			ui:setScreen(screen)
		end):place(column.x, column.y + (i - 1) % 7 * 58, column.width)
		self.buttons[i] = button
		self.root:add(button)
		function button:onHover() ui.main_menu.selected = i end
	end
	self:updateSelection()

end

function MainMenu:updateSelection()
	for i, button in ipairs(self.buttons) do
		button.variant = i == self.selected and "primary" or "secondary"
	end
end

---@param dt number
function MainMenu:update(dt)
	self:updateSelection()
	Stub.update(self, dt)
end

---@param event {name: string, time: number, [integer]: any}
---@return boolean?
function MainMenu:receive(event)
	if event.name ~= "keypressed" then return end
	local key = event[1]
	local previous = self.selected
	if key == "escape" then
		love.event.quit()
	elseif key == "return" or key == "kpenter" then
		self.buttons[self.selected]:activate()
	elseif key == "left" or key == "right" then
		self.selected = self.selected > 7 and self.selected - 7 or math.min(self.selected + 7, #self.destinations)
	elseif key == "up" or key == "down" then
		local first = self.selected <= 7 and 1 or 8
		local count = first == 1 and 7 or #self.destinations - 7
		self.selected = first + (self.selected - first + (key == "down" and 1 or -1)) % count
	else
		return
	end
	if self.selected ~= previous then Sounds.play("hover") end
	self:updateSelection()
	return true
end

return MainMenu
