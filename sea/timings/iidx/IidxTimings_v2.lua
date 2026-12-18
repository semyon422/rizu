local V1 = require("sea.timings.iidx.IidxTimings_v1")

---@class sea.IidxTimings_v2: sea.IidxTimings_v1
---@operator call: sea.IidxTimings_v2
local V2 = V1 + {}

V2.windows = {0.01667, 0.03333, 0.11667, 0.25000}

---@return sea.TimingValues
function V2:getTimingValues()
	local tvs = V1.getTimingValues(self)
	local good = self.windows[3]
	tvs.LongNoteEnd = {hit = {-good, good}, miss = {-good, good}}
	return tvs
end

return V2
