local class = require("class")

---@class rizu.gameplay.ScoreResult
---@operator call: rizu.gameplay.ScoreResult
---@field mode string
---@field hits integer
---@field misses integer
---@field pause_count integer
local ScoreResult = class()

---@param engine rizu.RhythmEngine
function ScoreResult:new(engine)
	self.mode = engine.mode
	self.hash = engine.chartmeta.hash
	self.index = engine.chartmeta.index
	self.hits, self.misses = engine:getHitCounts()
	self.pause_count = engine.pause_counter.count
end

return ScoreResult
