local View = require("gui.View")

---@class ui.views.DropdownHost : gui.View
---@operator call: ui.views.DropdownHost
---@field popup ui.views.Dropdown.Popup?
local DropdownHost = View + {}

---@param popup ui.views.Dropdown.Popup
function DropdownHost:open(popup)
	if self.popup then self.popup:close(true) end
	self.popup = popup
	self:add(popup)
end

---@param child gui.View
function DropdownHost:remove(child)
	View.remove(self, child)
	if self.popup == child then self.popup = nil end
end

return DropdownHost
