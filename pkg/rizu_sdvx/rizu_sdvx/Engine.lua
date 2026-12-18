local RulesEngine = require("rizu.engine.RulesEngine")
local Rules = require("rizu_sdvx.Rules")

---@class rizu_sdvx.Engine : rizu.RulesEngine
---@operator call: rizu_sdvx.Engine
---@field rules rizu_sdvx.Rules
local SdvxEngine = RulesEngine + {}

function SdvxEngine:createRules()
	return Rules(self.chart)
end

return SdvxEngine
