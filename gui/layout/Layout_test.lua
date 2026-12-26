local Layout = require("gui.layout.Layout")
local View = require("gui.View")

local test = {}

---@param t testing.T
function test.inset_and_place(t)
	local rect = {x = 5, y = 10, width = 100, height = 50}
	local inner = Layout.inset(rect, {1, 2, 3, 4})
	t:tdeq(inner, {x = 6, y = 12, width = 96, height = 44})
	local v = View():setRect(Layout.place(inner, 30, 20, 0.5, 1))
	t:tdeq({v.x, v.y, v.width, v.height}, {39, 36, 30, 20})
	t:eq(Layout.inset(rect, 80).width, 0)
	t:has_error(function() Layout.inset(rect, -1) end)
end

---@param t testing.T
function test.pack_reads_current_sizes_without_owning_views(t)
	local rect = {x = 3, y = 5, width = 100, height = 40}
	local a = View():setRect(0, 0, 20, 10)
	local b = View():setRect(0, 0, 12, 16)
	local w, h = Layout.row(rect, {a, b}, 4, 0.5)
	t:tdeq({w, h, a.x, a.y, b.x, b.y}, {36, 16, 3, 20, 27, 17})
	a:setRect(0, 0, 40, 20)
	t:eq(b.x, 27)
	w, h = Layout.column(rect, {a, b}, 3, 1)
	t:tdeq({w, h, a.x, a.y, b.x, b.y}, {40, 39, 63, 5, 91, 28})
	t:eq(a.parent, nil)
	t:tdeq({Layout.column(rect, {}, 10)}, {0, 0})
end

---@param t testing.T
function test.mixed_fonts_share_baseline_and_include_descenders(t)
	local a = View():setRect(0, 0, 40, 30)
	local b = View():setRect(0, 0, 10, 20)
	function a:getBaseline() return 27 end
	function b:getBaseline() return 12 end
	local w, h, baseline = Layout.row({x = 0, y = 2, width = 0, height = 0}, {a, b}, 1, "baseline")
	t:tdeq({w, h, baseline, a.y, b.y}, {51, 35, 27, 2, 17})
end

---@param t testing.T
function test.split_shares_remaining_pixels_and_clamps_overflow(t)
	local rect = {x = 7, y = 2, width = 101, height = 20}
	local tracks = Layout.split("row", rect, {10, "*", "*"}, 2)
	t:tdeq(tracks[2], {x = 19, y = 2, width = 44, height = 20})
	t:tdeq(tracks[3], {x = 65, y = 2, width = 43, height = 20})
	tracks = Layout.split("column", rect, {25, "*"})
	t:tdeq(tracks[2], {x = 7, y = 27, width = 101, height = 0})
	t:has_error(function() Layout.split("row", rect, {-1}) end)
end

return test
