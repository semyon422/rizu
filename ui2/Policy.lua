-- All measurements here refer to physical framebuffer pixels, not window points.
local Policy = {
	width = 1920,
	height = 1080,
	min_font = 10,
}

---@param size ui2.Size
---@return number scale
function Policy.scale(size)
	return math.min(size.width / Policy.width, size.height / Policy.height)
end

---@param design_size number
---@param scale number
---@return integer pixels
function Policy.font_size(design_size, scale)
	-- Keep the readability floor within a 32-unit label slot on tiny canvases.
	local floor = math.min(Policy.min_font, math.floor(32 * scale + 0.5))
	return math.max(1, floor, math.floor(design_size * scale + 0.5))
end

return Policy
