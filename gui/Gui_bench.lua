local Layout = require("gui.layout.Layout")
local Screen = require("gui.Screen")
local View = require("gui.View")

local test = {}

local VIEW_COUNT = 994
local MAX_DEPTH = 5
local ITERATIONS = 2000

local function noopDraw() end

---@param name string
---@param nodes integer
---@param iterations integer
---@param callback fun()
local function benchmark(name, nodes, iterations, callback)
	callback() -- Warm up the relevant LuaJIT traces.
	collectgarbage("collect")
	local start_time = love.timer.getTime()
	for _ = 1, iterations do
		callback()
	end
	local elapsed = love.timer.getTime() - start_time
	local milliseconds = elapsed * 1000 / iterations
	local throughput = nodes * iterations / elapsed / 1000000
	print(("GUI BENCH %-28s %4d views  %7.3f ms/pass  %7.2f M views/s"):format(
		name, nodes, milliseconds, throughput
	))
end

---@param parent gui.View
---@param count integer
local function addFlowItems(parent, count)
	for i = 1, count do
		local item = View()
		item:setRect(0, 0, 16 + i % 5, 20)
		item:setDraw(noopDraw)
		parent:add(item)
	end
end

---@return gui.Screen
---@return fun(gap: number)
local function makeDenseScreen()
	local screen = Screen()
	screen:resize(1920, 1080)
	local shell = screen.root:add(View())
	local sidebar = shell:add(View())
	local content = shell:add(View())
	local header = content:add(View())
	local body = content:add(View())
	local footer = content:add(View())
	addFlowItems(sidebar, 12)
	addFlowItems(header, 20)
	addFlowItems(footer, 20)
	for i = 1, 85 do
		local row = body:add(View():setRect(0, 0, 1800, 24))
		addFlowItems(row, 10)
	end

	local function layout(gap)
		shell:setRect(screen.root)
		local columns = Layout.split("row", shell, {64, "*"})
		sidebar:setRect(columns[1])
		content:setRect(columns[2])
		Layout.column(Layout.inset(sidebar, 8), sidebar.children, 8)
		local bands = Layout.split("column", {x = 0, y = 0, width = content.width, height = content.height}, {64, "*", 64})
		header:setRect(bands[1])
		body:setRect(bands[2])
		footer:setRect(bands[3])
		local bar = {x = 16, y = 8, width = header.width - 32, height = 48}
		Layout.row(bar, header.children, 12, 0.5)
		Layout.row(bar, footer.children, 10, 0.5)
		Layout.column({x = 12, y = 8, width = body.width - 24, height = body.height - 16}, body.children, gap)
		local line = {x = 0, y = 0, width = 1800, height = 24}
		for _, row in ipairs(body.children) do
			Layout.row(line, row.children, 3, 0.5)
		end
	end
	layout(2)
	return screen, layout
end

---@param view gui.View
---@param depth integer
---@return integer count
---@return integer max_depth
local function measureTree(view, depth)
	local count = 1
	local max_depth = depth
	for i = 1, #view.children do
		local child_count, child_depth = measureTree(view.children[i], depth + 1)
		count = count + child_count
		max_depth = math.max(max_depth, child_depth)
	end
	return count, max_depth
end

---Pure worst-case layout without Screen cache or renderer work.
function test.dense_1000_view_layout()
	local screen, layout = makeDenseScreen()
	local count, max_depth = measureTree(screen.root, 0)
	benchmark("dense layout", count, ITERATIONS, function()
		layout(2)
	end)
	assert(count == VIEW_COUNT)
	assert(max_depth == MAX_DEPTH)
end

---Full CPU-side rebuild: layout, flatten/update caches, and renderer command
---generation. Renderer:draw is deliberately never called.
function test.dense_1000_view_screen_rebuild()
	local screen, layout = makeDenseScreen()
	screen:relayout()
	local count = #screen.views
	benchmark("layout+flatten+renderer", count, ITERATIONS, function()
		layout(2)
		screen:relayout()
	end)
	assert(count == VIEW_COUNT)
	assert(screen.renderer.command_count == 902 * 3)
end

---Simulates a layout-affecting style change every frame, including invalidation
---and Screen:flush coalescing rather than calling the internal rebuild directly.
function test.dense_1000_view_mutating_layout()
	local screen, layout = makeDenseScreen()
	screen:flush()
	local gap = 1
	benchmark("mutation+flush", #screen.views, ITERATIONS, function()
		gap = 3 - gap
		layout(gap)
		screen:flush()
	end)
	assert(#screen.views == VIEW_COUNT)
	assert(screen.dirty == false)
end

return test
