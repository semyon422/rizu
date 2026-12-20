local RulesEngine = require("rizu.engine.RulesEngine")
local Rules = require("rizu.gamemodes.catch.Rules")

---@class rizu.gamemodes.catch.Engine : rizu.RulesEngine
---@operator call: rizu.gamemodes.catch.Engine
---@field rules rizu.gamemodes.catch.Rules
local CatchEngine = RulesEngine + {}

function CatchEngine:createRules()
	self.sound_index = 0
	local rules = Rules(self.chart)
	self.healthsSource = rules.health
	return rules
end

function CatchEngine:updateNotes()
	RulesEngine.updateNotes(self)
	local rules = self.rules
	for i = self.sound_index + 1, #rules.events do
		local event = rules.events[i]
		if event.hit then
			self:playSamples(rules.objects[event.index].sounds)
		end
	end
	self.sound_index = #rules.events
end

return CatchEngine
