-- Build-time only: turn shape families into SVG and describe optional stretch regions.
package.path = "./aqua/?.lua;" .. package.path
local json = require("json")

---@alias design.atlas.Color [number, number, number, number?]

---@class design.atlas.ColorFill
---@field type "color"
---@field color design.atlas.Color

---@class design.atlas.GradientStop
---@field offset number Position from 0 to 1.
---@field color design.atlas.Color

---@class design.atlas.LinearGradientFill
---@field type "linear_gradient"
---@field angle number 0 is left-to-right; 90 is top-to-bottom.
---@field stops design.atlas.GradientStop[]

---@alias design.atlas.Fill design.atlas.ColorFill|design.atlas.LinearGradientFill

---@class design.atlas.Definition
---@field width integer
---@field height integer
---@field border_radius number?
---@field corner_radii? {top_left?: number, top_right?: number, bottom_right?: number, bottom_left?: number}
---@field rounding_power number? 2 is circular; larger values produce squarer corners.
---@field fills design.atlas.Fill[]
---@field horizontal? integer
---@field fixed_height? integer
---@field shade_alpha? boolean
---@field slice integer? Insets used to create a nine-slice.
---@field stroke design.atlas.Stroke?

---@class design.atlas.StrokeWidths
---@field left number?
---@field top number?
---@field right number?
---@field bottom number?

---@class design.atlas.Stroke
---@field width number|design.atlas.StrokeWidths
---@field color design.atlas.Color

---@type table<string, design.atlas.Definition>
local definitions = require("design.ui_atlas.sprites")
local cos, sin, abs, pi = math.cos, math.sin, math.abs, math.pi
local corners = {"top_left", "top_right", "bottom_right", "bottom_left"}

---@param c design.atlas.Color
---@return number[]
local function color(c)
	assert(type(c) == "table" and (#c == 3 or #c == 4), "expected RGB(A)")
	for _, channel in ipairs(c) do assert(channel >= 0 and channel <= 1, "invalid color") end
	return {c[1], c[2], c[3], c[4] or 1}
end

-- Quarter superellipse arcs: p=2 is round, p=3/4 preserves the original squircle silhouettes.
---@param w number
---@param h number
---@param radii number[]
---@param p number
---@param inset number
---@return string
local function path(w, h, radii, p, inset)
	---@type string[]
	local points = {}
	for i, radius in ipairs(radii) do
		local r = math.max(0, radius - inset)
		local x = (i == 1 or i == 4) and inset + r or w - inset - r
		local y = i <= 2 and inset + r or h - inset - r
		local segments = r == 0 and 1 or math.max(8, math.ceil(r * 2))
		for j = 0, segments do
			local a = pi + (i - 1 + j / segments) * pi / 2
			local cx, cy = cos(a), sin(a)
			---@param v number
			local function signed(v)
				if abs(v) < 1e-12 then return 0 end
				return (v < 0 and -1 or 1) * abs(v) ^ (2 / p)
			end
			points[#points + 1] = ("%.5f %.5f"):format(x + r * signed(cx), y + r * signed(cy))
		end
	end
	return "M" .. table.concat(points, " L") .. " Z"
end

---@param name string
---@param shape design.atlas.Definition
---@return table
local function compile(name, shape)
	local w, h = shape.width, shape.height
	assert(w > 0 and w % 1 == 0 and h > 0 and h % 1 == 0, "invalid dimensions: " .. name)
	---@type number[]
	local radii = {}
	local p = shape.rounding_power or 2
	assert(p >= 1 and p < math.huge)
	for i, corner in ipairs(corners) do
		local r = (shape.corner_radii or {})[corner] or shape.border_radius or 0
		assert(r >= 0 and r <= math.min(w, h) / 2 and (not shape.slice or r <= shape.slice), "invalid radius: " .. name)
		radii[i] = r
	end
	---@type number[]?
	local base
	local monochrome, alpha = true, 0
	---@param c design.atlas.Color
	local function inspect(c)
		local v = color(c)
		if v[4] == 0 then return end
		if not base then base = v end
		for i = 1, 3 do if abs(v[i] - base[i]) > 1e-9 then monochrome = false end end
		alpha = math.max(alpha, v[4])
	end
	for _, f in ipairs(shape.fills) do
		if f.type == "color" then
			inspect(f.color)
		else
			assert(f.type == "linear_gradient" and #f.stops >= 2, "invalid fill: " .. name)
			local last = -1
			for _, s in ipairs(f.stops) do
				assert(s.offset >= 0 and s.offset <= 1 and s.offset >= last, "invalid stop: " .. name)
				last = s.offset; inspect(s.color)
			end
		end
	end
	if shape.stroke then inspect(shape.stroke.color) end
	assert(#shape.fills > 0, "empty fills: " .. name)
	base = base or {1, 1, 1, 1}
	if alpha == 0 then alpha = 1 end
	---@param c design.atlas.Color
	---@return string, number
	local function paint(c)
		local v = color(c)
		if monochrome then return "#ffffff", v[4] / alpha end
		return ("#%02x%02x%02x"):format(math.floor(v[1] * 255 + .5), math.floor(v[2] * 255 + .5), math.floor(v[3] * 255 + .5)), v[4]
	end
	local outline = path(w, h, radii, p, 0)
	local svg = {('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">'):format(w, h)}
	for i, fill in ipairs(shape.fills) do
		local ink, opacity = "", 1
		if fill.type == "color" then
			ink, opacity = paint(fill.color)
		else
			local a = math.rad(fill.angle)
			local dx, dy = cos(a), sin(a)
			local span = abs(dx) * w + abs(dy) * h
			svg[#svg + 1] = ('<defs><linearGradient id="g%d" gradientUnits="userSpaceOnUse" x1="%g" y1="%g" x2="%g" y2="%g">'):format(i, (w - dx * span) / 2,
				(h - dy * span) / 2, (w + dx * span) / 2, (h + dy * span) / 2)
			for _, s in ipairs(fill.stops) do
				local c, o = paint(s.color)
				svg[#svg + 1] = ('<stop offset="%g" stop-color="%s" stop-opacity="%g"/>'):format(s.offset, c, o)
			end
			svg[#svg + 1] = "</linearGradient></defs>"
			ink, opacity = ("url(#g%d)"):format(i), 1
		end
		svg[#svg + 1] = ('<path d="%s" fill="%s" fill-opacity="%g"/>'):format(outline, ink, opacity)
	end
	local stroke = shape.stroke
	if stroke then
		local widths = stroke.width
		local l, t, r, b = 0, 0, 0, 0
		if type(widths) == "number" then
			l, t, r, b = widths, widths, widths, widths
		else
			l, t, r, b = widths.left or 0, widths.top or 0, widths.right or 0, widths.bottom or 0
		end
		assert(l >= 0 and t >= 0 and r >= 0 and b >= 0, "negative stroke width: " .. name)
		assert(l + r < w and t + b < h, "invalid stroke: " .. name)
		local c, o = paint(stroke.color)
		if l == t and t == r and r == b then
			svg[#svg + 1] = ('<path d="%s %s" fill-rule="evenodd" fill="%s" fill-opacity="%g"/>'):format(outline, path(w, h, radii, p, l), c, o)
		else
			svg[#svg + 1] = ('<defs><clipPath id="edge"><path d="%s"/></clipPath></defs>'):format(outline)
			svg[#svg + 1] = ('<path clip-path="url(#edge)" d="M0 0H%dV%dH0Z M%g %gV%gH%gV%gZ" fill-rule="evenodd" fill="%s" fill-opacity="%g"/>'):format(w, h, l,
				t, h - b, w - r, t, c, o)
		end
	end
	svg[#svg + 1] = "</svg>"
	---@type number[]?
	local tint
	if monochrome and (base[1] ~= 1 or base[2] ~= 1 or base[3] ~= 1 or alpha ~= 1) then
		tint = {base[1], base[2], base[3], alpha}
	end
	return {
		name = name,
		width = w,
		height = h,
		svg = table.concat(svg),
		slice = shape.slice,
		horizontal = shape.horizontal,
		fixed_height = shape.fixed_height,
		mask = monochrome,
		shade_alpha = shape.shade_alpha,
		tint = tint
	}
end

---@type table[]
local output = {}
for name, shape in pairs(definitions) do output[#output + 1] = compile(name, shape) end
io.write(json.encode(output))
