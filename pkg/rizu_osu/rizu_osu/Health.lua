local IHealthsSource = require("rizu.engine.ScoreEngine.IHealthsSource")

---@class rizu_osu.Health : rizu.IHealthsSource
---@operator call: rizu_osu.Health
---@field breaks {start: number, finish: number}[]
---@field combo_ends boolean[]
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
local function range(difficulty, low, mid, high)
	if difficulty < 5 then return low + (mid - low) * difficulty / 5 end
	return mid + (high - mid) * (difficulty - 5) / 5
end

---@param rules rizu_osu.CircleRules
function Health:new(rules)
	local data = rules.chart.data ---@type chart.osu.AimData
	local difficulty = data.hp_drain_rate or 5
	self.hp, self.failed = 200, false
	self.time = rules.objects[1].time - rules.preempt
	self.breaks, self.break_index = {}, 1
	self.combo_ends, self.combo_bonus = {}, 14
	self.miss = range(difficulty, 6, 25, 40)
	self.part_miss = range(difficulty, 4, 15, 28)
	self.gains = {[50] = range(difficulty, 3.2, 0.4, 0.4), [100] = range(difficulty, 17.6, 2.2, 2.2), [300] = 6}
	self.normal, self.combo = 1, 1
	self.drain = 50

	---@type number, integer
	local last, b = self.time, 1
	local breaks = data.breaks or {} ---@type {start: number, finish: number}[]
	---@type number[], number[], number[]
	local gaps, durations, gains = {}, {}, {}
	for i, object in ipairs(rules.objects) do
		local gap = math.max(0, object.time - last)
		while breaks[b] and breaks[b].finish <= object.time do
			local pause = breaks[b]
			if pause.start >= last then
				local start = (data.format_version or 14) < 8 and pause.start or last
				gap = start - last + object.time - pause.finish
				self.breaks[#self.breaks + 1] = {start = start, finish = object.time}
				b = b + 1
				break
			end
			b = b + 1
		end
		local slider, spinner = rules.sliders[i], rules.spinners[i]
		---@type number
		local finish = slider and slider.timing.end_time or object.end_time or object.time
		gaps[i], durations[i], gains[i] = gap, math.max(0, finish - math.max(last, object.time)), 6
		last = math.max(last, finish)
		if slider then
			gains[i] = gains[i] + 4
			for _, part in ipairs(slider.timing.checkpoints) do
				gains[i] = gains[i] + (part.kind == "tick" and 3 or 4)
			end
		elseif spinner then
			gains[i] = gains[i] + spinner.required_turns * 2 * 1.7
		end
		self.combo_ends[i] = i == #rules.objects or rules.objects[i + 1].combo_number == 1
	end
	self.finish = last

	-- Stable tunes drain and recovery against a perfect run, including excess healing above 200.
	local minimum = range(difficulty, 195, 160, 60)
	local combo_min = range(difficulty, 198, 170, 80)
	local end_min = range(difficulty, 198, 180, 80)
	local recovery = range(difficulty, 8, 4, 0)
	while true do
		local hp, excess, low_combos = 200, 0, 0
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

---@param hit boolean
---@param kind string
function Health:sliderPart(hit, kind)
	if hit then self:increase(kind == "tick" and 3 or 4)
	else self:reduce(self.part_miss) end
end

---@param index integer
---@param value integer
function Health:judge(index, value)
	if self.failed then return end
	if value < 100 then self.combo_bonus = 6
	elseif value == 100 then self.combo_bonus = math.min(self.combo_bonus, 10) end
	if value == 0 then
		self:reduce(self.miss)
	else
		self:increase(self.gains[value])
		if self.combo_ends[index] then
			self.hp = math.min(200, self.hp + self.combo_bonus * self.combo)
		end
	end
	if self.combo_ends[index] then self.combo_bonus = 14 end
end

return Health
