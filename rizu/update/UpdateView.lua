local class = require("class")
local utf8 = require("utf8")

---@param hex string
---@param alpha number?
---@return [number, number, number, number]
local function rgb(hex, alpha)
	return {
		tonumber(hex:sub(1, 2), 16) / 255,
		tonumber(hex:sub(3, 4), 16) / 255,
		tonumber(hex:sub(5, 6), 16) / 255,
		alpha or 1,
	}
end

local CANVAS = rgb("201E2E") -- --canvas-bg / --checker-b
local CANVAS_ALT = rgb("262433") -- --checker-a (white 2.5%) over --canvas-bg
local PANEL = rgb("2E2A42") -- --panel-bg
local WELL = rgb("191724") -- --well-bg
local STRONG = rgb("161522") -- --panel-strong-border / --panel-hard-shadow
local ACCENT = rgb("9EE024") -- .zzz-btn-primary
local ACCENT_HOVER = rgb("B0EF35")
local ON_ACCENT = rgb("14121C")
local TEXT = rgb("F3F2F7")
local MUTED = rgb("F3F2F7", 0.62)
local DIVIDER = rgb("3D3756") -- --btn-secondary-bg
local MARK_DIM = rgb("F3F2F7", 0.35)

local background_shader_code = [[
extern vec2 u_size;

vec4 effect(vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords) {
	vec2 cell = floor(screen_coords / 64.0);
	float checker = mod(cell.x + cell.y, 2.0);
	vec3 col = mix(vec3(0.125, 0.118, 0.180), vec3(0.149, 0.141, 0.200), checker);
	vec2 d = screen_coords / u_size - 0.5;
	col *= 1.0 - dot(d, d) * 0.35;
	return vec4(col, 1.0);
}
]]

local TIPS = {
	"MORE BUGS ADDED THAN FIXED",
	"NEW AI SLOP UPDATE JUST RELEASED",
	"DELETING THE GAME...",
	"TECHNICAL DEBT MY BELOWED",
	"THIS IS THE LAST UPDATE EVER",
	"MADE WITH LOVE",
	"HELP ME I AM TRAPPED HERE",
	"HEHEHE",
	"PUSH EVERY SINGLE THING DIRECTLY INTO PROD",
	"WHO WOULD HAVE THOUGHT MAKING A VSRG WOULD TAKE 12 YEARS",
	"WE USE YOUR BUG REPORTS AS A TOILET PAPER"
}

local CARD_W, CARD_H = 520, 204
local PAD = 24
local BAR_Y, BAR_H = 102, 12
local BUTTON_X, BUTTON_Y, BUTTON_W, BUTTON_H = CARD_W - PAD - 118, 150, 118, 36
local STRIP_H = 30
local TIP_GAP = 28

---@class rizu.update.UpdateView
---@operator call: rizu.update.UpdateView
---@field background_shader love.Shader?
---@field background_tried boolean
---@field background_w number?
---@field background_h number?
---@field tip_widths {[number]: number}
---@field ticker_width number
local UpdateView = class()

---@param updater rizu.update.Updater
function UpdateView:new(updater)
	self.updater = updater
	self.heading = love.graphics.newFont(28)
	self.label = love.graphics.newFont(15)
	self.detail = love.graphics.newFont(14)
	self.background_tried = false
	self.tip_widths = {}
	self.ticker_width = 0
	for i, tip in ipairs(TIPS) do
		self.tip_widths[i] = self.detail:getWidth(tip)
		self.ticker_width = self.ticker_width + self.tip_widths[i] + TIP_GAP
	end
end

local function layout()
	local w, h = love.graphics.getDimensions()
	local scale = math.min(1, w / 600, h / 300)
	return math.floor(w / 2 - CARD_W / 2 * scale), math.floor(h / 2 - CARD_H / 2 * scale), scale, w, h
end

---@param x number
---@param y number
---@return boolean
function UpdateView:overSkip(x, y)
	local left, top, scale = layout()
	x, y = (x - left) / scale, (y - top) / scale
	return x >= BUTTON_X and x <= BUTTON_X + BUTTON_W and y >= BUTTON_Y and y <= BUTTON_Y + BUTTON_H
end

---@param g love.graphics
---@param w number
---@param h number
function UpdateView:drawBackground(g, w, h)
	if not self.background_tried then
		self.background_tried = true
		if g.newShader then
			local ok, shader = pcall(g.newShader, background_shader_code)
			if ok then self.background_shader = shader end
		end
	end
	local shader = self.background_shader
	if shader and (self.background_w ~= w or self.background_h ~= h) then
		shader:send("u_size", {w, h})
		self.background_w, self.background_h = w, h
	end
	if shader then
		g.setShader(shader)
		g.setColor(1, 1, 1)
		g.rectangle("fill", 0, 0, w, h)
		g.setShader()
		return
	end
	g.clear(CANVAS)
	g.setColor(unpack(CANVAS_ALT))
	for row = 0, math.floor(h / 64) do
		for col = 0, math.floor(w / 64) do
			if (col + row) % 2 == 0 then
				g.rectangle("fill", col * 64, row * 64, 64, 64)
			end
		end
	end
end

---@param g love.graphics
---@param x number
---@param y number
---@param w number
---@param from number
---@param to number
local function drawBar(g, x, y, w, from, to)
	g.setColor(unpack(WELL))
	g.rectangle("fill", x, y, w, BAR_H)
	g.setColor(unpack(ACCENT))
	local lo = math.max(x, x + from)
	local hi = math.min(x + w, x + to)
	if hi > lo then g.rectangle("fill", lo, y, hi - lo, BAR_H) end
end

---@param g love.graphics
---@param w number
---@param h number
function UpdateView:drawTicker(g, w, h)
	local y = h - STRIP_H
	g.setColor(unpack(WELL))
	g.rectangle("fill", 0, y, w, STRIP_H)
	g.setColor(unpack(DIVIDER))
	g.rectangle("fill", 0, y, w, 1)

	local text_y = y + math.floor((STRIP_H - self.detail:getHeight()) / 2)
	local offset = (love.timer.getTime() * 90) % self.ticker_width
	---@type number
	local x = -offset
	g.setScissor(0, y, w, STRIP_H)
	g.setColor(unpack(TEXT))
	local i = 1
	while x < w do
		g.print(TIPS[i], self.detail, x, text_y)
		---@type number
		local after = x + self.tip_widths[i]
		g.setColor(unpack(MUTED))
		g.rectangle("fill", after + 11, text_y + 7, 6, 6)
		g.setColor(unpack(TEXT))
		x = after + TIP_GAP
		i = i % #TIPS + 1
	end
	g.setScissor()
end

function UpdateView:draw()
	local g = love.graphics
	local u = self.updater
	local x, y, scale, w, h = layout()
	local total = u.total or 0
	local downloaded = u.downloaded or 0
	local progress = total > 0 and downloaded / total or 0
	local inner_w = CARD_W - PAD * 2
	g.push("all")
	g.origin()
	self:drawBackground(g, w, h)

	g.translate(x, y)
	g.scale(scale)
	-- Hard shadow and panel.
	g.setColor(unpack(STRONG))
	g.rectangle("fill", 6, 6, CARD_W, CARD_H)
	g.setColor(unpack(PANEL))
	g.rectangle("fill", 0, 0, CARD_W, CARD_H)
	g.setColor(1, 1, 1, 0.08)
	g.rectangle("line", 0, 0, CARD_W, CARD_H)
	-- Corner brackets.
	g.setColor(unpack(ACCENT))
	local b, arm, off = 3, 14, 6
	g.rectangle("fill", -off, -off, arm, b)
	g.rectangle("fill", -off, -off, b, arm)
	g.rectangle("fill", CARD_W + off - arm, -off, arm, b)
	g.rectangle("fill", CARD_W + off - b, -off, b, arm)
	g.rectangle("fill", -off, CARD_H + off - b, arm, b)
	g.rectangle("fill", -off, CARD_H + off - arm, b, arm)
	g.rectangle("fill", CARD_W + off - arm, CARD_H + off - b, arm, b)
	g.rectangle("fill", CARD_W + off - b, CARD_H + off - arm, b, arm)

	-- Title, with the 2x2 mark from the mockup. The lit cell runs clockwise: TL -> TR -> BR -> BL.
	local mark_order = {0, 1, 3, 2}
	local mark_active = mark_order[math.floor(love.timer.getTime() * 10) % 4 + 1]
	for i = 0, 3 do
		local mx, my = PAD + (i % 2) * 8, 32 + math.floor(i / 2) * 8
		if i == mark_active then g.setColor(unpack(ACCENT)) else g.setColor(unpack(MARK_DIM)) end
		g.rectangle("fill", mx, my, 6, 6)
	end
	g.setColor(unpack(TEXT))
	g.print("Updating Rizu", self.heading, PAD + 20, 20)
	if total > 0 then
		g.setColor(unpack(ACCENT))
		g.printf(("%d%%"):format(progress * 100), self.heading, PAD, 20, inner_w, "right")
	end

	g.setColor(unpack(MUTED))
	local status = u.status or ""
	local _, invalid = utf8.len(status)
	if invalid then status = status:sub(1, invalid - 1) .. "..." end
	if self.detail:getWidth(status) > inner_w then
		local start = 1
		repeat
			start = utf8.offset(status, 2, start)
		until self.detail:getWidth("..." .. status:sub(start)) <= inner_w
		status = "..." .. status:sub(start)
	end
	g.print(status, self.detail, PAD, 68)

	if total > 0 then
		drawBar(g, PAD, BAR_Y, inner_w, 0, inner_w * progress)
		g.setColor(unpack(TEXT))
		g.print(("%d downloaded"):format(downloaded), self.label, PAD, 120)
		g.printf(("%d left"):format(total - downloaded), self.label, PAD, 120, inner_w, "right")
	else
		local block = 80
		local pos = (love.timer.getTime() * 140) % (inner_w + block) - block
		drawBar(g, PAD, BAR_Y, inner_w, pos, pos + block)
	end

	if not u.installing then
		g.setColor(unpack(MUTED))
		g.print("Skip to keep downloading while you play.", self.detail, PAD, BUTTON_Y + 11)
		if self:overSkip(love.mouse.getPosition()) then
			g.setColor(unpack(ACCENT_HOVER))
		else
			g.setColor(unpack(ACCENT))
		end
		g.rectangle("fill", BUTTON_X, BUTTON_Y, BUTTON_W, BUTTON_H)
		g.setColor(unpack(ON_ACCENT))
		g.printf("Skip  [Esc]", self.label, BUTTON_X, BUTTON_Y + 7, BUTTON_W, "center")
	end
	g.pop()

	self:drawTicker(g, w, h)
end

return UpdateView
