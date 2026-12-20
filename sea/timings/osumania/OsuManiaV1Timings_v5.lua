local V4 = require("sea.timings.osumania.OsuManiaV1Timings_v4")
local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")

---@class sea.OsuManiaV1Timings_v5: sea.OsuManiaV1Timings_v4
---@operator call: sea.OsuManiaV1Timings_v5
local V5 = V4 + {}

---@param od number
function V5:getBaseIntWindows(od)
	-- Stable truncates the final window, after subtracting 3 * OD.
	local offset = math.ceil(3 * od)
	return {
		perfect = 16,
		great = 64 - offset,
		good = 97 - offset,
		ok = 127 - offset,
		meh = 151 - offset,
		miss = 188 - offset,
	}
end

---@param od number
---@return sea.TimingValues
function V5:getTimingValues(od)
	local tvs = V4.getTimingValues(self, od)
	local w = self:getNoteWindows(od)
	tvs.LongNoteStart = {hit = {-w.meh, w.meh}, miss = {-w.miss, w.meh}}
	tvs.LongNoteEnd = {hit = {-w.meh, w.ok}, miss = {-w.meh, w.meh}}
	return tvs
end

---@param tvs sea.TimingValues
---@return sea.Timings?
---@return sea.Subtimings?
function V5:match(tvs)
	local offset = math.floor(tvs.ShortNote.miss[1] * 1000 + 188.5)
	local od = math.floor(offset * 10 / 3) / 10
	if od >= 0 and od <= 10 and self:getTimingValues(od):equals(tvs) then
		return Timings("osuod", od), Subtimings("scorev", 1)
	end
end

return V5
