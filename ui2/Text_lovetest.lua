local Text = require("ui2.Text")
local lg = love.graphics
local test = {}

local function loadText()
	if not lg.isActive() then assert(love.window.setMode(640, 360)) end
	Text.load()
	Text.reload({width = 960, height = 540, logical_width = 960, logical_height = 540, dpi = 1})
end

---@param t testing.T
function test.native_pixels_and_resize(t)
	loadText()
	local font = Text.font("Medium", 32)
	t:eq(Text.font("Medium", 31), font)
	local builds = 0
	local retained = Text.newBatch("Medium", 32, function(batch)
		builds = builds + 1
		batch:add("Rizu", 8, 4)
		batch:addf("UI2", 160, "right", 8, 44)
	end)
	local dynamic = Text.newBatch("Medium", 32)
	local function fill()
		dynamic:clear()
		dynamic:add("Rizu", 8, 4)
		dynamic:addf("UI2", 160, "right", 8, 44)
	end
	lg.push("all")
	local canvas = lg.newCanvas(128, 64, {dpiscale = 1})
	local function pixels()
		lg.setCanvas()
		local image = lg.readbackTexture(canvas)
		local bytes = image:getString()
		image:release()
		lg.setCanvas(canvas)
		lg.clear()
		return bytes
	end
	lg.setColor(1, 1, 1, 1)
	lg.setCanvas(canvas)
	lg.clear()
	lg.origin()
	lg.print("Rizu", font, 9, 6)
	lg.printf("UI2", font, 9, 26, 80, "right")
	local reference = pixels()
	lg.translate(5.2, 3.8)
	lg.scale(0.5)
	Text.print("Medium", 32, "Rizu", 8, 4)
	Text.printf("Medium", 32, "UI2", 8, 44, 160, "right")
	t:assert(pixels() == reference)
	fill()
	dynamic:draw()
	t:assert(pixels() == reference)
	retained:draw()
	t:assert(pixels() == reference)
	t:eq(builds, 1)
	Text.reload({width = 1920, height = 1080, logical_width = 960, logical_height = 540, dpi = 2})
	t:eq(builds, 2)
	t:assert(Text.font("Medium", 32) ~= font)
	t:eq(retained.native:getFont(), Text.font("Medium", 32))
	t:eq(dynamic.native:getWidth(), 0)
	lg.pop()
	canvas:release()
	Text.unload()
end

---@param t testing.T
function test.warmed_text_paths(t)
	loadText()
	local retained = Text.newBatch("Regular", 28, function(batch) batch:add("Menu", 0, 0) end)
	local dynamic = Text.newBatch("Regular", 28)
	local function run()
		for _ = 1, 1000 do
			Text.print("Regular", 28, "Menu", 0, 0)
			Text.printf("Regular", 28, "Menu", 0, 0, 200, "center")
			dynamic:clear()
			dynamic:add("Menu", 0, 0)
			dynamic:addf("Menu", 200, "center", 0, 30)
			dynamic:draw()
			retained:draw()
		end
	end
	-- LuaCov's line hook allocates on every executed line.
	local hook, mask, count = debug.gethook()
	debug.sethook()
	local ok, bytes = pcall(function()
		run()
		run()
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		run()
		return (collectgarbage("count") - before) * 1024
	end)
	collectgarbage("restart")
	if hook then debug.sethook(hook, mask, count) end
	assert(ok, bytes)
	print(("UI2 text: %.0f Lua heap bytes for 1000 warm iterations"):format(bytes))
	t:eq(bytes, 0)
	Text.unload()
end

---@param t testing.T
function test.shared_renderer_resets_between_ui_sessions(t)
	loadText()
	local builds = 0
	local batch = Text.newBatch("Regular", 24, function() builds = builds + 1 end)
	local shared = require("ui2.Text")
	t:eq(shared.font("Regular", 24), batch.native:getFont())
	Text.unload()
	loadText()
	t:eq(builds, 1)
	t:eq(shared.scale, 0.5)
	Text.unload()
end

return test
