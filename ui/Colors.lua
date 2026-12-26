-- Dark reference palette from design/Rizu Style Guide.html, board 1.
---@param rgb integer
---@return gui.Color
local function hex(rgb)
	return {math.floor(rgb / 65536) % 256 / 255, math.floor(rgb / 256) % 256 / 255, rgb % 256 / 255, 1}
end

return {
	canvas = hex(0x201e2e),
	header = hex(0x242234),
	panel = hex(0x2e2a42),
	well = hex(0x191724),
	button = hex(0x3d3756),
	button_hover = hex(0x4a4368),
	ink_strong = hex(0xffffff),
	ink = hex(0xf3f2f7),
	ink_soft = hex(0xd6d2e4),
	ink_muted = hex(0xaba5bd),
	ink_faint = hex(0x867f9c),
	accent = hex(0x9ee024),
	accent_hover = hex(0xb0ef35),
	accent_ink = hex(0x14121c),
	cyan = hex(0x38bdf8),
	amber = hex(0xf5b82e),
	danger = hex(0xff4d5e),
}
