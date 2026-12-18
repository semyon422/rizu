local V1 = require("sea.timings.quaver.QuaverTimings_v1")

---@class sea.QuaverTimings_v2: sea.QuaverTimings_v1
---@operator call: sea.QuaverTimings_v2
local V2 = V1 + {}

---@return sea.TimingValues
function V2:getTimingValues()
	local tvs = V1.getTimingValues(self)
	local okay = tvs.ShortNote.hit[2]
	tvs.ShortNote.miss[2] = okay
	tvs.LongNoteStart.miss[2] = okay
	local release = okay * 1.5
	tvs.LongNoteEnd = {hit = {-release, release}, miss = {-release, release}}
	return tvs
end

return V2
