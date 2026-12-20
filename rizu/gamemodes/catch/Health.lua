local OsuHealth = require("rizu.engine.OsuHealth")

---@class rizu.gamemodes.catch.Health : rizu.engine.OsuHealth
---@operator call: rizu.gamemodes.catch.Health
local Health = OsuHealth + {}

local gains = {fruit = 6, droplet = 3, tiny = 0.3, banana = 2}

---@param rules rizu.gamemodes.catch.Rules
function Health:new(rules)
	local data = rules.chart.data
	OsuHealth.new(self, data.hp_drain_rate or 5, rules.objects[1].time - rules.preempt)
	self.combo_broken = false
	local recovery = {} ---@type number[]
	for i, object in ipairs(rules.objects) do
		-- Stable assumes only a quarter of banana recovery during calibration.
		recovery[i] = object.kind == "banana" and 0.5 or gains[object.kind]
		self.combo_ends[i] = object.kind == "fruit" and (i == #rules.objects or rules.objects[i + 1].new_combo == true)
	end
	self:calibrate(rules.objects, data.breaks or {}, recovery, nil, false)
end

---@param index integer
---@param object chart.osu.CatchObject
---@param hit boolean
function Health:judge(index, object, hit)
	self:update(object.time)
	if self.failed then return end
	if object.new_combo then self.combo_broken = false end
	local kind = object.kind
	if hit then
		self:increase(gains[kind])
		if self.combo_ends[index] and not self.combo_broken then
			self.hp = math.min(200, self.hp + 14 * self.combo)
		end
	elseif kind == "fruit" or kind == "droplet" then
		self:reduce(self.miss)
		self.combo_broken = true
	end
end

return Health
