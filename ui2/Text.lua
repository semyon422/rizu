local class = require("class")
local Policy = require("ui2.Policy")
local lg = love.graphics
local floor = math.floor

---@alias ui2.Text.Face "Regular"|"Medium"|"Bold"
---@alias ui2.Text.Content string|table

---@class ui2.Text.Batch
---@operator call: ui2.Text.Batch
---@field face ui2.Text.Face
---@field size integer
---@field native love.Text
---@field populate? fun(batch: ui2.Text.Batch)
local Batch = class()

---@class ui2.Text
local Text = {scale = 1, dpi = 1}

local ready = false
local data = {} ---@type table<string, love.FileData>
local fonts = {} ---@type table<string, table<integer, love.Font>>
-- A removed view's batches should not live until the next UI reload.
local batches = setmetatable({}, {__mode = "k"}) ---@type table<ui2.Text.Batch, boolean>

function Text.load()
	for _, face in ipairs({"Regular", "Medium", "Bold"}) do
		data[face] = love.filesystem.newFileData("resources/fonts/Rubik/Rubik-" .. face .. ".ttf") --[[@as love.FileData]]
		fonts[face] = {}
	end
end

---@param face ui2.Text.Face
---@param size integer
---@return love.Font
function Text.font(face, size)
	local pixels = Policy.font_size(size, Text.scale)
	local cache = fonts[face]
	local font = cache[pixels]
	if not font then
		local new_font = lg.newFont --[[@as fun(data: love.FileData, size: integer, hinting: love.HintingMode, dpi: number): love.Font]]
		font = new_font(data[face], pixels, "normal", 1)
		font:setFilter("nearest", "nearest")
		cache[pixels] = font
	end
	return font
end

local function clear()
	for batch in pairs(batches) do
		if batch.native then batch.native:release() end
	end
	for _, cache in pairs(fonts) do
		for pixels, font in pairs(cache) do
			font:release()
			cache[pixels] = nil
		end
	end
end

---@param size ui2.Size
function Text.reload(size)
	clear()
	Text.scale = Policy.scale(size)
	Text.dpi = size.dpi
	ready = true
	for batch in pairs(batches) do batch:rebuild() end
end

function Text.unload()
	ready = false
	clear()
	for face, file in pairs(data) do
		file:release()
		data[face] = nil
	end
	for batch in pairs(batches) do batches[batch] = nil end
	Text.scale, Text.dpi = 1, 1
end

-- Transform the anchor once. Glyphs stay upright at one raster pixel per framebuffer pixel.
---@param dpi number
---@param x number
---@param y number
---@return number, number
local function beginText(dpi, x, y)
	local px, py = lg.transformPoint(x, y)
	lg.push()
	lg.origin()
	lg.scale(1 / dpi, 1 / dpi)
	return floor(px * dpi + 0.5), floor(py * dpi + 0.5)
end

---@param face ui2.Text.Face
---@param size integer
---@param value ui2.Text.Content
---@param x number
---@param y number
function Text.print(face, size, value, x, y)
	local font = Text.font(face, size)
	x, y = beginText(Text.dpi, x, y)
	lg.print(value, font, x, y)
	lg.pop()
end

---@param face ui2.Text.Face
---@param size integer
---@param value ui2.Text.Content
---@param x number
---@param y number
---@param width number
---@param align love.AlignMode?
function Text.printf(face, size, value, x, y, width, align)
	local font = Text.font(face, size)
	x, y = beginText(Text.dpi, x, y)
	lg.printf(value, font, x, y, math.max(1, floor(width * Text.scale + 0.5)), align or "left")
	lg.pop()
end

---Supply populate for retained content. Omit it for a batch refilled each frame.
---@param face ui2.Text.Face
---@param size integer
---@param populate? fun(batch: ui2.Text.Batch)
---@return ui2.Text.Batch
function Text.newBatch(face, size, populate)
	local batch = Batch()
	batch.face, batch.size, batch.populate = face, size, populate
	batches[batch] = true
	if ready then batch:rebuild() end
	return batch
end

function Batch:rebuild()
	self.native = lg.newTextBatch(Text.font(self.face, self.size))
	if self.populate then self.populate(self) end
end

function Batch:clear()
	self.native:clear()
end

---@param value ui2.Text.Content
---@param x number
---@param y number
function Batch:add(value, x, y)
	local scale = Text.scale
	self.native:add(value, floor(x * scale + 0.5), floor(y * scale + 0.5))
end

---@param value ui2.Text.Content
---@param width number
---@param align love.AlignMode
---@param x number
---@param y number
function Batch:addf(value, width, align, x, y)
	local scale = Text.scale
	self.native:addf(value, math.max(1, floor(width * scale + 0.5)), align,
		floor(x * scale + 0.5), floor(y * scale + 0.5))
end

---@param x number?
---@param y number?
function Batch:draw(x, y)
	local px, py = beginText(Text.dpi, x or 0, y or 0)
	lg.draw(self.native, px, py)
	lg.pop()
end

return Text
