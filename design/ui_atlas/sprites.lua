-- Rizu Style Guide.html, boards 2–3: fixed-height rounded white masks.
---@param height integer
---@param radius integer
---@return design.atlas.Definition
local function button(height, radius)
	return {
		width = radius * 2 + 1,
		height = height,
		border_radius = radius,
		horizontal = radius,
		fills = {{type = "color", color = {1, 1, 1, 1}}},
	}
end

return {
	button = button(38, 10),
	button_small = button(26, 8),
}
