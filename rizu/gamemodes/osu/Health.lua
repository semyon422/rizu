local OsuHealth = require("rizu.engine.OsuHealth")

---@class rizu.gamemodes.osu.Health : rizu.engine.OsuHealth
---@operator call: rizu.gamemodes.osu.Health
local Health = OsuHealth + {}

---@param rules rizu.gamemodes.osu.CircleRules
function Health:new(rules)
	local data = rules.chart.data ---@type chart.osu.AimData
	local difficulty = data.hp_drain_rate or 5
	OsuHealth.new(self, difficulty, rules.objects[1].time - rules.preempt)
	self.combo_bonus = 14
	self.part_miss = OsuHealth.range(difficulty, 4, 15, 28)
	self.gains = {[50] = OsuHealth.range(difficulty, 3.2, 0.4, 0.4), [100] = OsuHealth.range(difficulty, 17.6, 2.2, 2.2), [300] = 6}

	---@type number[], number[]
	local finishes, gains = {}, {}
	for i, object in ipairs(rules.objects) do
		local slider, spinner = rules.sliders[i], rules.spinners[i]
		---@type number
		local finish = slider and slider.timing.end_time or object.end_time or object.time
		finishes[i], gains[i] = finish, 6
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
	self:calibrate(rules.objects, data.breaks or {}, gains, finishes, (data.format_version or 14) >= 8)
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
