local RulesEngine = require("rizu.engine.RulesEngine")
local Rules = require("rizu.gamemodes.sdvx.Rules")

---@class rizu.gamemodes.sdvx.Engine : rizu.RulesEngine
---@operator call: rizu.gamemodes.sdvx.Engine
---@field rules rizu.gamemodes.sdvx.Rules
local SdvxEngine = RulesEngine + {}

function SdvxEngine:createRules()
	return Rules(self.chart)
end

return SdvxEngine
