local V2 = require("sea.timings.stepmania.EtternaTimings_v2")

---@class sea.EtternaTimings_v3: sea.EtternaTimings_v2
---@operator call: sea.EtternaTimings_v3
local V3 = V2 + {}

---@param judge integer
---@return sea.TimingValues
function V3:getTimingValues(judge)
	local tvs = V2.getTimingValues(self, judge)
	-- A release within the hold life remaining at the tail can still complete the hold.
	tvs.LongNoteEnd = {hit = {-0.25, 0}, miss = {-0.25, 0}}
	return tvs
end

return V3
