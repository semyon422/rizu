local Sprite = require("gui.Sprite")

---@class gui.AtlasImage : gui.Sprite
---@operator call: gui.AtlasImage
---@field atlas love.Image
---@field quad love.Quad
---@field tint gui.Color?
---@field width number Source-pixel width
---@field height number Source-pixel height
local AtlasImage = Sprite + {}

---@param atlas love.Image
---@param quad love.Quad
---@param pixel_ratio number?
function AtlasImage:new(atlas, quad, pixel_ratio)
	Sprite.new(self, pixel_ratio)
	self.atlas = atlas
	self.quad = quad

	local _, _, width, height = quad:getViewport()
	self.width = width
	self.height = height
end

---@param x number?
---@param y number?
---@param r number?
---@param sx number?
---@param sy number?
---@param ox number?
---@param oy number?
---@param kx number?
---@param ky number?
function AtlasImage:draw(x, y, r, sx, sy, ox, oy, kx, ky)
	local ratio = self.pixel_ratio
	local tint = self.tint
	local lg = love.graphics
	local r0, g, b, a = 1, 1, 1, 1
	if tint then
		r0, g, b, a = lg.getColor()
		lg.setColor(r0 * tint[1], g * tint[2], b * tint[3], a * tint[4])
	end
	love.graphics.draw(
		self.atlas, self.quad, x or 0, y or 0, r,
		(sx or 1) / ratio,
		(sy or sx or 1) / ratio,
		ox and ox * ratio,
		oy and oy * ratio,
		kx, ky
	)
	if tint then lg.setColor(r0, g, b, a) end
end

---@return number
function AtlasImage:getWidth()
	return self.width / self.pixel_ratio
end

---@return number
function AtlasImage:getHeight()
	return self.height / self.pixel_ratio
end

---@return number
---@return number
function AtlasImage:getDimensions()
	return self:getWidth(), self:getHeight()
end

function AtlasImage:release()
	self.quad:release()
end

return AtlasImage
