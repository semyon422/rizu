local Screen = require("gui.Screen")
local FlowContainer = require("gui.layout.FlowContainer")
local UiActions = require("ui.UiActions")
local Colors = require("ui.Colors")
local Button = require("ui.views.Button")
local Label = require("ui.views.Label")
local Rectangle = require("ui.views.Rectangle")

---@class ui.screens.result_v2.LocalResult : gui.Screen
---@operator call: ui.screens.result_v2.LocalResult
local LocalResult = Screen + {}

---@param ui ui.UserInterface
function LocalResult:new(ui)
	Screen.new(self)
	self.ui = ui
	local l = ui.localization
	self.root:add(Rectangle(Colors.background)):anchorFill(0, 0, 0, 0)
	local content = self.root:add(FlowContainer({direction = "column", gap = 32, align = 0.5}))
	self.mode = content:add(Label({font_name = "bold", font_size = 32, color = Colors.accent}))
	local stats = content:add(FlowContainer({direction = "row", gap = 96}))
	local function counter(key)
		local column = stats:add(FlowContainer({direction = "column", align = 0.5}))
		local count = column:add(Label({font_name = "bold", font_size = 72}))
		column:add(Label({font_name = "regular", font_size = 24, text = l:get(key)}))
		column:fitContent():setWidth(260)
		return count
	end
	self.hits = counter("gameplay.result.hits")
	self.misses = counter("gameplay.result.misses")
	stats:fitContent()

	local actions = content:add(FlowContainer({direction = "row", gap = 12}))
	actions:add(Button(l:get("gameplay.pause.leave"), function() ui:setScreen(ui.song_select) end)):setSize(180, 60)
	actions:add(Button(l:get("gameplay.result.replay"), function() self:start(true) end)):setSize(260, 60)
	actions:add(Button(l:get("gameplay.pause.restart"), function() self:start(false) end, {variant = "primary"})):setSize(180, 60)
	actions:fitContent()
	content:fitContent():setAlignment(0.5, 0.5)
end

function LocalResult:enter()
	local result = assert(self.ui.api.result:getResult())
	self.mode:setText(result.mode:upper())
	self.hits:setText(tostring(result.hits))
	self.misses:setText(tostring(result.misses))
	self.root:setOpacity(0):fadeIn(0.3, "OutQuint")
end

---@param replay boolean
function LocalResult:start(replay)
	local ui = self.ui
	local path = ui.play_options and ui.play_options.path
	ui.play_options = {path = path, replay = replay}
	ui:setScreen(ui.chart_loading)
end

---@param inputs gui.Inputs
function LocalResult:onHandleInputs(inputs)
	if inputs:consumeActionJustPressed(UiActions.cancel) or inputs:consumeActionJustPressed(UiActions.accept) then
		self.ui:setScreen(self.ui.song_select)
	elseif inputs:consumeActionJustPressed(UiActions.gameplay_retry) then
		self:start(false)
	end
end

---@param event table
function LocalResult:receive(event)
	if event.name == "keypressed" and event[1] == "r" then
		self:start(true)
		return true
	end
end

return LocalResult
