local V2 = require("sea.timings.osumania.OsuManiaV2Timings_v2")
local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")

---@class sea.OsuManiaV2Timings_v3: sea.OsuManiaV2Timings_v2
---@operator call: sea.OsuManiaV2Timings_v3
local V3 = V2 + {}

---@param od number
---@param multiplier number
local function windows(od, multiplier)
	---@param ms number
	local function window(ms)
		return (math.floor(ms) + 0.5) * multiplier / 1000
	end
	-- Match lazer’s midpoint interpolation before flooring, including OD 9.
	local slope = od > 5 and (13.9 - 19.4) or (19.4 - 22.4)
	return {
		perfect = window(19.4 + slope * ((od - 5) / 5)),
		great = window(64 - 3 * od),
		good = window(97 - 3 * od),
		ok = window(127 - 3 * od),
		meh = window(151 - 3 * od),
		miss = window(188 - 3 * od),
	}
end

---@param od number
function V3:getNoteWindows(od)
	return windows(od, 1)
end

---@param od number
function V3:getTailWindows(od)
	return windows(od, 1.5)
end

---@param od number
---@return sea.TimingValues
function V3:getTimingValues(od)
	local tvs = V2.getTimingValues(self, od)
	for _, window in pairs({tvs.ShortNote, tvs.LongNoteStart, tvs.LongNoteEnd}) do
		window.hit[2] = -window.hit[1]
		window.miss[2] = window.hit[2]
	end
	return tvs
end

---@param tvs sea.TimingValues
---@return sea.Timings?
---@return sea.Subtimings?
function V3:match(tvs)
	local offset = math.floor(tvs.ShortNote.miss[1] * 1000 + 189)
	local od = math.floor(offset * 10 / 3) / 10
	if od >= 0 and od <= 10 and self:getTimingValues(od):equals(tvs) then
		return Timings("osuod", od), Subtimings("scorev", 2)
	end
end

return V3
