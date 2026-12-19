local IHealthsSource = require("rizu.engine.ScoreEngine.IHealthsSource")

---@class rizu.engine.OsuHealth : rizu.IHealthsSource
---@operator call: rizu.engine.OsuHealth
---@field breaks {start: number, finish: number}[]
---@field combo_ends boolean[]
---@field hp number
---@field combo number
---@field normal number
---@field drain number
local Health = IHealthsSource + {}

---@return number
function Health:getHealths()
	return self.hp
end

---@return number
function Health:getMaxHealths()
	return 200
end

---@return boolean
function Health:isFailed()
	return self.failed
end

---@param difficulty number
---@param low number
---@param mid number
---@param high number
---@return number
function Health.range(difficulty, low, mid, high)
	if difficulty < 5 then return low + (mid - low) * difficulty / 5 end
	return mid + (high - mid) * (difficulty - 5) / 5
end

---@param difficulty number
---@param start number
function Health:new(difficulty, start)
	self.difficulty = difficulty
	self.hp, self.failed = 200, false
	self.time = start
	self.breaks, self.break_index = {}, 1
	self.combo_ends = {}
	self.miss = Health.range(difficulty, 6, 25, 40)
	self.normal, self.combo = 1, 1
	self.drain = 50
end

---@param objects {time: number}[]
---@param breaks {start: number, finish: number}[]
---@param gains number[]
---@param finishes number[]?
---@param modern_breaks boolean
function Health:calibrate(objects, breaks, gains, finishes, modern_breaks)
	local difficulty = self.difficulty
	---@type number, integer
	local last, b = self.time, 1
	---@type number[], number[]
	local gaps, durations = {}, {}
	for i, object in ipairs(objects) do
		local gap = math.max(0, object.time - last)
		while breaks[b] and breaks[b].finish <= object.time do
			local pause = breaks[b]
			if pause.start >= last then
				local start = modern_breaks and last or pause.start
				gap = start - last + object.time - pause.finish
				self.breaks[#self.breaks + 1] = {start = start, finish = object.time}
				b = b + 1
				break
			end
			b = b + 1
		end
		gaps[i] = gap
		local finish = finishes and finishes[i] or object.time
		durations[i] = math.max(0, finish - math.max(last, object.time))
		last = math.max(last, finish)
	end
	self.finish = last

	-- Stable tunes drain and recovery against a perfect run, including excess healing above 200.
	local minimum = Health.range(difficulty, 195, 160, 60)
	local combo_min = Health.range(difficulty, 198, 170, 80)
	local end_min = Health.range(difficulty, 198, 180, 80)
	local recovery = Health.range(difficulty, 8, 4, 0)
	while true do
		local hp = 200 ---@type number
		local excess = 0 ---@type number
		local low_combos = 0 ---@type integer
		local retry = false
		for i, gain in ipairs(gains) do
			local drop = gaps[i] * self.drain
			hp = hp - drop
			if hp <= minimum then
				self.drain = self.drain * 0.96
				retry = true
				break
			end
			local heal = gain * self.normal + (self.combo_ends[i] and 14 * self.combo or 0)
			local cost = durations[i] * self.drain
			hp = math.min(200, math.max(0, hp - cost) + heal)
			excess = math.max(-200, excess - drop - cost) + heal
			if self.combo_ends[i] and hp < combo_min then
				low_combos = low_combos + 1
				if low_combos > 2 then
					self.combo, self.normal = self.combo * 1.07, self.normal * 1.03
					retry = true
					break
				end
			end
		end
		if not retry then
			if hp < end_min then
				self.drain, self.combo = self.drain * 0.94, self.combo * 1.01
			elseif excess < recovery * #gains then
				self.drain, self.combo = self.drain * 0.96, self.combo * 1.02
			else
				return
			end
			self.normal = self.normal * 1.01
		end
	end
end

---@param amount number
function Health:reduce(amount)
	self.hp = math.max(0, self.hp - amount)
	if self.hp == 0 then self.failed = true end
end

---@param time number
function Health:update(time)
	time = math.min(time, self.finish)
	while self.time < time do
		local pause = self.breaks[self.break_index]
		if not pause or time <= pause.start then
			self:reduce((time - self.time) * self.drain)
			self.time = time
		else
			self:reduce((pause.start - self.time) * self.drain)
			self.time = pause.finish
			self.break_index = self.break_index + 1
		end
	end
end

---@param amount number
function Health:increase(amount)
	if not self.failed then self.hp = math.min(200, self.hp + self.normal * amount) end
end

return Health
