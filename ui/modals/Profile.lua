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
	self:add(ModalFooter(on_close, localization:get("settings.close")))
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
