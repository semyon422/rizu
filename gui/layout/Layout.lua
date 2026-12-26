---@class gui.Rect
---@field x number
---@field y number
---@field width number
---@field height number

---@alias gui.layout.Padding number|[number, number, number, number]

local Layout = {}

---@param n number
local function checkSize(n)
	assert(n >= 0 and n < math.huge, "expected a finite non-negative size")
end

---@param n number
local function checkAlign(n)
	assert(n >= 0 and n <= 1, "expected alignment in [0, 1]")
end

---@param rect gui.Rect
---@param padding gui.layout.Padding
---@return gui.Rect
function Layout.inset(rect, padding)
	local l, t, r, b = 0, 0, 0, 0
	if type(padding) == "number" then
		l, t, r, b = padding, padding, padding, padding
	else
		assert(#padding == 4, "expected left, top, right, bottom")
		l, t, r, b = unpack(padding)
	end
	checkSize(l)
	checkSize(t)
	checkSize(r)
	checkSize(b)
	return {
		x = rect.x + l, y = rect.y + t,
		width = math.max(0, rect.width - l - r),
		height = math.max(0, rect.height - t - b),
	}
end

---@param rect gui.Rect
---@param width number
---@param height number
---@param ax number?
---@param ay number?
---@return gui.Rect
function Layout.place(rect, width, height, ax, ay)
	ax, ay = ax or 0, ay or 0
	checkAlign(ax)
	checkAlign(ay)
	checkSize(width)
	checkSize(height)
	return {
		x = rect.x + math.floor((rect.width - width) * ax + 0.5),
		y = rect.y + math.floor((rect.height - height) * ay + 0.5),
		width = width, height = height,
	}
end

---@param row boolean
---@param rect gui.Rect
---@param views gui.View[]
---@param gap number
---@param align number|"baseline"
---@return number width
---@return number height
---@return number? baseline
local function pack(row, rect, views, gap, align)
	checkSize(gap)
	local above, below = nil, 0 ---@type number?, number
	if type(align) == "string" then
		assert(row and align == "baseline", "expected baseline alignment in a row")
		for _, view in ipairs(views) do
			local baseline = view.getBaseline and view:getBaseline()
			if baseline then
				above = math.max(above or baseline, baseline)
				below = math.max(below, view.height - baseline)
			end
		end
		align = 0
	else
		checkAlign(align)
	end

	local main, cross = 0, (above or 0) + below
	for i, view in ipairs(views) do
		if i > 1 then main = main + gap end
		local w, h = view.width, view.height
		if row then
			local baseline = above and view.getBaseline and view:getBaseline()
			local y = baseline and above - baseline or math.floor((rect.height - h) * align + 0.5)
			view:setRect(rect.x + main, rect.y + y, w, h)
			main, cross = main + w, math.max(cross, h)
		else
			local x = math.floor((rect.width - w) * align + 0.5)
			view:setRect(rect.x + x, rect.y + main, w, h)
			main, cross = main + h, math.max(cross, w)
		end
	end
	if row then return main, cross, above end
	return cross, main
end

---@param rect gui.Rect
---@param views gui.View[]
---@param gap number?
---@param align number|"baseline"?
---@return number width
---@return number height
---@return number? baseline
function Layout.row(rect, views, gap, align)
	return pack(true, rect, views, gap or 0, align or 0)
end

---@param rect gui.Rect
---@param views gui.View[]
---@param gap number?
---@param align number?
---@return number width
---@return number height
function Layout.column(rect, views, gap, align)
	local w, h = pack(false, rect, views, gap or 0, align or 0)
	return w, h
end

---@param axis "row"|"column"
---@param rect gui.Rect
---@param sizes (number|"*")[]
---@param gap number?
---@return gui.Rect[]
function Layout.split(axis, rect, sizes, gap)
	assert(axis == "row" or axis == "column", "expected row or column")
	gap = gap or 0
	checkSize(gap)
	local row = axis == "row"
	local remaining = (row and rect.width or rect.height) - gap * math.max(0, #sizes - 1)
	local stars = 0
	for _, size in ipairs(sizes) do
		if type(size) == "string" then
			assert(size == "*", "expected a fixed size or *")
			stars = stars + 1
		else
			checkSize(size)
			remaining = remaining - size
		end
	end

	local tracks = {} ---@type gui.Rect[]
	local offset = 0
	for i, size in ipairs(sizes) do
		if type(size) == "string" then
			size = math.max(0, math.floor(remaining / stars + 0.5))
			remaining, stars = remaining - size, stars - 1
		end
		---@cast size number
		if row then
			tracks[i] = {x = rect.x + offset, y = rect.y, width = size, height = rect.height}
		else
			tracks[i] = {x = rect.x, y = rect.y + offset, width = rect.width, height = size}
		end
		offset = offset + size + gap
	end
	return tracks
end

return Layout
