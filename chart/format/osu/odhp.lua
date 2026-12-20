local odhp = {}

---@param od number
---@return integer
function odhp.od3(od)
	return math.floor(3 * od)
end

---@param x number
---@param n integer
---@return integer
function odhp.round_od_int(x, n)
	assert(n >= 3 and math.floor(n) == n)
	return math.max(math.floor(x * n), math.ceil(odhp.od3(x) / 3 * n))
end

---@param x number
---@param n integer
---@return number
function odhp.round_od(x, n)
	return odhp.round_od_int(x, n) / n
end

--- osu hp is too compicated, just round it down
---@param x number
---@param n integer
---@return integer
function odhp.round_hp_int(x, n)
	return math.floor(x * n)
end

---@param x number
---@param n integer
---@return number
function odhp.round_hp(x, n)
	return odhp.round_hp_int(x, n) / n
end

---@param raw chart.osu.RawOsu
---@param hp number
---@param cs number
---@param od number
---@return integer
function odhp.peppyStars(raw, hp, cs, od)
	local objects = raw.HitObjects
	local drain = math.floor((objects[#objects].time - objects[1].time - raw.Events.break_time) / 1000)
	local density = drain > 0 and math.min(16, #objects * 8 / drain) or 16
	local stars = (hp + cs + od + density) / 38 * 5
	-- Stable uses Math.Round with ties to even.
	return stars % 2 == 0.5 and math.floor(stars) or math.floor(stars + 0.5)
end

return odhp
