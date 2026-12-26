local class = require("class")
local ResizeGate = require("ui.ResizeGate")
local Text = require("ui.Text")
local Atlas = require("ui.Atlas")
local Colors = require("ui.Colors")
local lg = love.graphics

---@class ui.Viewport
---@operator call: ui.Viewport
---@field gate ui.ResizeGate
---@field rebuilds integer
local Viewport = class()

function Viewport:new()
	self.gate = ResizeGate.new()
	self.rebuilds = 0
end

---@param previous ui.Size?
---@return ui.Size?
local function current_size(previous)
	if love.window.isMinimized() then return nil end
	local w, h = lg.getPixelDimensions()
	local lw, lh = lg.getDimensions()
	local dpi = lg.getDPIScale()
	if w <= 0 or h <= 0 or lw <= 0 or lh <= 0 or dpi <= 0 then return nil end
	if previous and w == previous.width and h == previous.height and lw == previous.logical_width
		and lh == previous.logical_height and dpi == previous.dpi then
		return previous
	end
	return {width = w, height = h, logical_width = lw, logical_height = lh, dpi = dpi}
end

---@param size ui.Size
function Viewport:rebuild(size)
	self.rebuilds = self.rebuilds + 1
	Text.reload(size)
	print(("UI rebuild %d: %dx%d, DPI %.2f"):format(self.rebuilds, size.width, size.height, size.dpi))
end

function Viewport:load()
	Atlas.load()
	Text.load()
	local size = current_size(self.gate.observed)
	if size then
		local now = love.timer.getTime()
		self.gate:observe(size, now - 0.15)
		if self.gate:poll(size, now) then self:rebuild(size) end
	end
end

function Viewport:unload()
	Text.unload()
	Atlas.unload()
	self.gate = ResizeGate.new()
end

function Viewport:resize()
	self.gate:event(love.timer.getTime())
end

---@return ui.Size? resized
function Viewport:update()
	local size = current_size(self.gate.observed)
	if self.gate:poll(size, love.timer.getTime()) and size then
		self:rebuild(size)
		return size
	end
end

---@return boolean
function Viewport:ready()
	return not self.gate.pending
end

---@return boolean
function Viewport:beginFrame()
	local size = current_size(self.gate.observed)
	self.gate:observe(size, love.timer.getTime())
	lg.origin()
	lg.clear(0, 0, 0, 1)
	if self.gate.pending or not size then return false end
	lg.clear(Colors.canvas)
	return true
end

return Viewport
