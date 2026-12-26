local class = require("class")

---Fixed-height horizontal caps with a stretchable body, usually the shared white pixel.
---@class gui.HorizontalSlice
---@operator call: gui.HorizontalSlice
---@field left gui.AtlasImage
---@field middle gui.AtlasImage
---@field right gui.AtlasImage
---@field height number
---@field tint gui.Color?
local HorizontalSlice = class()

---@param left gui.AtlasImage
---@param middle gui.AtlasImage
---@param right gui.AtlasImage
---@param tint gui.Color?
function HorizontalSlice:new(left, middle, right, tint)
	self.left, self.middle, self.right = left, middle, right
	self.height = left.height
	self.tint = tint
end

---@param width number
---@param height number?
function HorizontalSlice:draw(width, height)
	height = height or self.height
	if width <= 0 or height <= 0 then return end
	local sy = height / self.height
	local sx = math.min(sy, width / (self.left.width + self.right.width))
	local left, right = self.left.width * sx, self.right.width * sx
	local center = math.max(0, width - left - right)
	local tint = self.tint
	local lg = love.graphics
	local r, g, b, a = 1, 1, 1, 1
	if tint then
		r, g, b, a = lg.getColor()
		lg.setColor(r * tint[1], g * tint[2], b * tint[3], a * tint[4])
	end
	self.left:draw(0, 0, 0, sx, sy)
	if center > 0 then self.middle:draw(left, 0, 0, center / self.middle.width, height / self.middle.height) end
	self.right:draw(width - right, 0, 0, sx, sy)
	if tint then lg.setColor(r, g, b, a) end
end

return HorizontalSlice
