-- A pure state machine: sample the real framebuffer, not event dimensions.
---@class ui2.Size
---@field width integer Physical framebuffer pixels
---@field height integer
---@field logical_width number LÖVE drawing coordinates
---@field logical_height number
---@field dpi number

---@class ui2.ResizeGate
---@field built ui2.Size?
---@field observed ui2.Size?
---@field pending boolean
---@field last_change number
local Gate = {}
Gate.__index = Gate

---@param a ui2.Size?
---@param b ui2.Size?
---@return boolean
local function same(a, b)
	return a == b or (a ~= nil and b ~= nil and a.width == b.width and a.height == b.height
		and a.logical_width == b.logical_width and a.logical_height == b.logical_height and a.dpi == b.dpi)
end

---@return ui2.ResizeGate
function Gate.new()
	return setmetatable({pending = true, last_change = 0}, Gate)
end

---@param now number Monotonic seconds
function Gate:event(now)
	self.pending = true
	self.last_change = now
end

---@param size ui2.Size? nil while the framebuffer is invalid or minimized
---@param now number
function Gate:observe(size, now)
	if not same(self.observed, size) then
		self.observed = size
		self:event(now)
	end
end

---@param size ui2.Size?
---@param now number
---@return boolean rebuild
function Gate:poll(size, now)
	self:observe(size, now)
	if not self.pending or not size or now - self.last_change < 0.15 then
		return false
	end
	self.pending = false
	if same(self.built, size) then
		return false
	end
	self.built = size
	return true
end

return Gate
