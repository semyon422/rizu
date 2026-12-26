-- Rizu Style Guide.html, boards 2–3: fixed-height rounded white masks.
-- Focus outline: 2 px line at a 2 px offset (outer radius = radius + 4).
---@param height integer
---@param radius integer
---@param focus boolean
---@return design.atlas.Definition
local function button(height, radius, focus)
	local border = focus and 2 or 0
	local outset = focus and 4 or 0
	local cap = radius + outset
	return {
		width = cap * 2 + 1,
		height = height + outset * 2,
		border_radius = cap,
		horizontal = cap,
		fills = {{type = "color", color = {1, 1, 1, focus and 0 or 1}}},
		stroke = focus and {width = border, color = {1, 1, 1, 1}} or nil,
	}
end

return {
	button = button(38, 10, false),
	button_focus = button(38, 10, true),
	button_small = button(26, 8, false),
	button_small_focus = button(26, 8, true),
}
