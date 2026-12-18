local V2 = require("sea.timings.bmsrank.LunaticRaveTimings_v2")
local Timings = require("sea.chart.Timings")

---@class sea.LunaticRaveTimings_v3: sea.LunaticRaveTimings_v2
---@operator call: sea.LunaticRaveTimings_v3
local V3 = V2 + {}

---@type {[integer]: number[]}
local windows = {
	[0] = {0.008, 0.024, 0.040, 0.200}, -- Very hard
	[1] = {0.015, 0.030, 0.060, 0.200}, -- Hard
	[2] = {0.018, 0.040, 0.100, 0.200}, -- Normal
	[3] = {0.021, 0.060, 0.120, 0.200}, -- Easy
}
windows[4] = windows[2] -- Invalid #RANK uses LR2's default (Normal) windows
V3.windows = windows

---@param rank integer
---@return sea.TimingValues
function V3:getTimingValues(rank)
	local tvs = V2.getTimingValues(self)
	local good = (windows[rank] or windows[2])[3]
	tvs.ShortNote.miss[1] = -1
	tvs.LongNoteStart = {hit = {-0.2, good}, miss = {-1, good}}
	tvs.LongNoteEnd = {hit = {-good, 0}, miss = {-good, 0}}
	return tvs
end

---@param tvs sea.TimingValues
---@return sea.Timings?
function V3:match(tvs)
	for rank = 0, 3 do
		if self:getTimingValues(rank):equals(tvs) then
			return Timings("bmsrank", rank)
		end
	end
end

return V3
