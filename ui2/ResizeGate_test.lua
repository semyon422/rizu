local Gate = require("ui2.ResizeGate")
local Policy = require("ui2.Policy")

local test = {}

---@param width integer
---@param height integer
---@param dpi? number
---@return ui2.Size
local function size(width, height, dpi)
	dpi = dpi or 1
	return {width = width, height = height, logical_width = width / dpi, logical_height = height / dpi, dpi = dpi}
end

---@param t testing.T
function test.rebuilds_only_after_stable_changes(t)
	local a, b, c = size(1280, 720), size(1920, 1080), size(800, 600)
	local g = Gate.new()
	local count = 0
	---@param s ui2.Size?
	---@param time number
	local function poll(s, time)
		if g:poll(s, time) then count = count + 1 end
	end
	poll(a, 0)
	t:assert(g.pending and count == 0)
	poll(a, 0.151)
	t:assert(not g.pending and count == 1)
	-- A duplicate event with an unchanged framebuffer blacks briefly, no reload.
	g:event(1)
	poll(a, 1.1)
	t:assert(g.pending and count == 1)
	poll(a, 1.151)
	t:assert(not g.pending and count == 1)
	-- Repeated size events restart the quiet period; only the final size is built.
	g:event(2)
	poll(b, 2)
	g:event(2.1)
	poll(c, 2.1)
	poll(c, 2.24)
	t:assert(g.pending and count == 1)
	poll(c, 2.251)
	t:assert(not g.pending and count == 2)
	-- A transient other size that returns to the built size does not reload.
	poll(a, 3)
	poll(c, 3.08)
	poll(c, 3.231)
	t:assert(not g.pending and count == 2)
	-- Invalid/minimized framebuffer never builds, and same-size restore reuses the UI.
	poll(nil, 4)
	poll(nil, 5)
	t:assert(g.pending and count == 2)
	poll(c, 5.1)
	poll(c, 5.251)
	t:assert(not g.pending and count == 2)
	-- Polling alone catches missed resize events and DPI-only changes.
	poll(size(800, 600, 2), 6)
	t:assert(g.pending and count == 2)
	poll(size(800, 600, 2), 6.151)
	t:assert(not g.pending and count == 3)
end

---@param t testing.T
function test.viewport_and_font_scale(t)
	t:assert(Policy.scale(size(1366, 768)) == 768 / 1080)
	t:assert(Policy.scale(size(960, 540)) == 0.5)
	t:assert(Policy.scale(size(1, 1)) == 1 / 1920)
	t:assert(Policy.scale(size(240, 800)) == 240 / 1920)
	t:assert(Policy.scale(size(1920, 720)) == 720 / 1080)
	t:assert(Policy.scale(size(1366, 768, 2)) == 768 / 1080) -- HiDPI logical width/height are irrelevant.
	t:assert(Policy.scale(size(1920, 1080)) == 1)
	t:assert(Policy.scale(size(1920, 768)) == 768 / 1080)
	t:assert(Policy.font_size(10, 1) == 10)
	t:assert(Policy.font_size(6, 1) == 10)
	t:assert(Policy.font_size(22, 240 / 1920) == 4)
	t:assert(Policy.font_size(22, 1 / 1920) == 1)
	t:assert(Policy.font_size(10, Policy.scale(size(1920, 1080))) == 10)
	t:assert(Policy.scale(size(2560, 1440)) == 4 / 3)
	t:assert(Policy.scale(size(15360, 8640)) == 8)
end

return test
