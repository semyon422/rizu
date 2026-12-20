local class = require("class")

---@class rizu.gamemodes.osu.Spinner
---@operator call: rizu.gamemodes.osu.Spinner
---@field last_angle number?
---@field last_time number?
local Spinner = class()

Spinner.center_x = 256
Spinner.center_y = 192
Spinner.dead_radius = 16
Spinner.max_turns_per_second = 8

---@param object chart.osu.AimObject
---@param od number
function Spinner:new(object, od)
	self.start_time = object.time
	self.end_time = assert(object.end_time)
	local duration = self.end_time - self.start_time
	local rate = od < 5 and 3 + 0.4 * od or 5 + 0.5 * (od - 5)
	self.required_turns = math.floor(duration * rate + 1e-9) / 2
	self.half_turns = 0
	self.angle_sum = 0
end

function Spinner:resetSample()
	self.last_angle, self.last_time = nil, nil
end

---@return number
function Spinner:getTurns()
	return self.angle_sum / (2 * math.pi)
end

---@return integer
function Spinner:grade()
	local extra = self.half_turns - self.required_turns * 2
	if extra < 0 then return 0 end
	if extra == 0 then return 50 end
	if extra == 1 then return 100 end
	return 300
end

---@param time number
---@param x number
---@param y number
---@param held boolean
---@param paused boolean
---@return integer points
function Spinner:receive(time, x, y, held, paused)
	local dx, dy = x - self.center_x, y - self.center_y
	if paused or not held or time < self.start_time or time > self.end_time or dx * dx + dy * dy < self.dead_radius ^ 2 then
		self:resetSample()
		return 0
	end
	local angle = math.atan2(dy, dx)
	if self.last_angle and self.last_time and time > self.last_time then
		local delta = (angle - self.last_angle + math.pi) % (2 * math.pi) - math.pi
		local limit = (time - self.last_time) * self.max_turns_per_second * 2 * math.pi
		delta = math.max(-limit, math.min(limit, delta))
		self.angle_sum = self.angle_sum + math.abs(delta)
	end
	self.last_angle, self.last_time = angle, time
	local count = math.floor(self:getTurns() * 2 + 1e-9)
	if count <= self.half_turns then return 0 end
	self.half_turns = count
	local bonus = count - self.required_turns * 2 - 3
	if bonus > 0 and bonus % 2 == 0 then return 1100 end
	return count % 2 == 0 and 100 or 0
end

return Spinner
