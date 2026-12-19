local ScoreResult = require("rizu.gameplay.ScoreResult")

---@class rizu_mania.ScoreResult : rizu.gameplay.ScoreResult
---@operator call: rizu_mania.ScoreResult
local ManiaResult = ScoreResult + {}

---@param engine rizu_mania.Engine
function ManiaResult:new(engine)
	ScoreResult.new(self, engine)
	-- Keep the completed judging history for rescoring without retaining the rhythm engine.
	self.score_engine = engine.score_engine
	self.judges_count = engine.chartdiff.judges_count
end

return ManiaResult
