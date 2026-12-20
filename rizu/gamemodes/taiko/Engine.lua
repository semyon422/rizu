local RulesEngine = require("rizu.engine.RulesEngine")
local Rules = require("rizu.gamemodes.taiko.Rules")

---@class rizu.gamemodes.taiko.Engine : rizu.RulesEngine
---@operator call: rizu.gamemodes.taiko.Engine
---@field rules rizu.gamemodes.taiko.Rules
local TaikoEngine = RulesEngine + {}

function TaikoEngine:createRules()
	self.sound_index = 0
	local rules = Rules(self.chart)
	self.healthsSource = rules
	return rules
end

function TaikoEngine:updateNotes()
	RulesEngine.updateNotes(self)
	local rules = self.rules
	for i = self.sound_index + 1, #rules.sounds do
		self:playSamples(rules.objects[rules.sounds[i]].sounds)
	end
	self.sound_index = #rules.sounds
end

return TaikoEngine
