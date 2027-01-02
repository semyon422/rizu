local Button = require("ui.views.Button")
local Label = require("ui.views.Label")
local View = require("gui.View")
local ModalView = require("ui.ModalView")
local LocalProfile = require("ui.views.LocalProfile")
local ModalFooter = require("ui.views.ModalFooter")
local Panel = require("ui.views.Panel")
local Colors = require("ui.Colors")

---@class ui.modals.Profile : ui.ModalView
---@operator call: ui.modals.Profile
---@field profile ui.views.LocalProfile
local Profile = ModalView + {}

---@param api rizu.api.GameApi
---@param localization ui.localization.Localization
---@param on_close fun()
function Profile:new(api, localization, on_close)
	ModalView.new(self)
	self:anchorFill(0, 0, 0, 0):setOpacity(0):setVisible(false)
	self.handles_mouse_input = true
	self:add(Panel({color = Colors.panel})):anchorFill(0, 0, 0, 0)
	self.profile = self:add(LocalProfile(api, localization))
	self.profile:anchorFill(0, 0, 0, 92)
	local footer = self:add(ModalFooter(on_close, localization:get("settings.close")))
	local training = footer:add(View()):anchorFill(0, 0, 48, 0)
	local button = training:add(Button(localization:get("player.train"), function()
		api.library:trainPlayer()
	end, {variant = "primary", font_size = 20}))
	button:setSize(240, 52):setAlignment(1, .5)
	local status = training:add(Label({font_name = "medium", font_size = 20}))
	footer:setUpdate(function() training:setVisible(self.profile.source == "local") end)
	local function updateTraining()
		local running, count = api.library:getPlayerTraining()
		local text = count and localization:get("player.ready", {count = count}) or localization:get("player.requirements")
		if running then
			local task = api.library:getCacheStatus()
			text = localization:get("player.queued")
			if task.stage == "player_features" or task.stage == "player_fit" then
				text = localization:get("player." .. task.stage, {current = task.current, total = task.total})
			end
		end
		button.handles_mouse_input = not running
		button:setOpacity(running and .5 or 1)
		if status:getText() ~= text then
			status:setText(text)
			status:setAlignment(1, .5):addPosition(-264, 0)
		end
	end
	local unsubscribe_training, unsubscribe_progress ---@type fun(), fun()
	function training:load()
		unsubscribe_training = api.library:on("player_training_changed", updateTraining)
		unsubscribe_progress = api.library:on("cache_status_changed", updateTraining)
		updateTraining()
	end
	function training:unload()
		unsubscribe_training()
		unsubscribe_progress()
	end
end

function Profile:show()
	if self.profile.source == "local" then
		self.profile:refresh()
	else
		self.profile:setSource("local")
	end
	self:setVisible(true):fadeIn(0.2, "OutCubic")
end

function Profile:hide()
	self:transformTo("opacity", 0, 0.2, "InCubic", function()
		self:setVisible(false)
	end)
end

function Profile:onMouseClick()
	return true
end

return Profile
