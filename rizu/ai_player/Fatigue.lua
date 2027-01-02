local floor, max, min = math.floor, math.max, math.min

---@param times number[]
---@param ends number[]
---@param columns integer[]
---@param groups integer[]
---@param previous number[]
---@param chords integer[]
---@param occupied boolean[]
---@param judges integer
---@return number hand
---@return number wrist
---@return number[] shares
local function fatigue(times, ends, columns, groups, previous, chords, occupied, judges)
	local n = #times
	local shares = {0, 0}
	local length = 0 ---@type integer
	local hand, wrist, changes = {{}, {}, {}}, {{}, {}, {}}, {{}, {}, {}} ---@type number[][], number[][], number[][]
	local side_indices = {{}, {}, {}} ---@type integer[][]
	local ticks, jack = {}, {} ---@type integer[], number[]
	local origin = times[1]
	for i = 1, n do
		local t, e = times[i] - origin, ends[i] - origin
		local s, last = floor(t), floor(e)
		local h = groups[columns[i]] ---@type integer
		ticks[i] = s
		table.insert(side_indices[h], i)
		length = max(length, last)
		jack[i] = max(0, min(1, (.18 - previous[i]) / .08))
		hand[h][s] = (hand[h][s] or 0) + 1 + (occupied[i] and .25 or 0)
		wrist[h][s] = (wrist[h][s] or 0) + jack[i]
		if e > t then
			hand[h][last] = (hand[h][last] or 0) + .5
			local c = changes[h]
			local a, b = t - s, e - last
			c[s] = (c[s] or 0) + (1 - a)
			c[s + 1] = (c[s + 1] or 0) + a
			c[last] = (c[last] or 0) - (1 - b)
			c[last + 1] = (c[last + 1] or 0) - b
		end
	end
	for h, indices in ipairs(side_indices) do
		local k, last_col, last_t, last_size = 1, 0, 0, 0
		local run_start = 1 ---@type integer
		while k <= #indices do
			local first = indices[k]
			local time = times[first] - origin
			local stop = k + 1
			while indices[stop] and times[indices[stop]] - origin == time do stop = stop + 1 end
			local size, s = stop - k, ticks[first]
			wrist[h][s] = wrist[h][s] + 1 + .5 * (size - 1)
			local gap = time - last_t
			local speed = max(0, min(1, (.18 - gap) / .1))
			local switch = size == 1 and last_size == 1 and columns[first] ~= last_col and speed > 0
			if switch then
				hand[h][s] = hand[h][s] + speed
			else
				run_start = k
			end
			gap = floor(gap * 1e6 + .5) / 1e6
			local run = k - run_start + 1
			if run >= 3 and gap > 0 and gap <= .1 then
				local band = gap <= .07 and 1 or 2
				shares[band] = shares[band] + 1
			end
			k, last_col, last_t, last_size = stop, columns[first], time, size
		end
	end

	local dh, dw, dg = math.exp(-1 / 5), math.exp(-1 / 15), math.exp(-1 / 60)
	---@type number[], number[], number[]
	local held, prior_h, prior_w = {0, 0, 0}, {0, 0, 0}, {0, 0, 0}
	local general = 0 ---@type number
	local fh = 0 ---@type number
	local fw = 0 ---@type number
	local fg = 0 ---@type number
	local transfer = 0 ---@type number
	local peaks = {} ---@type number[]
	local i = 1
	for s = 0, length do
		local total = 0 ---@type number
		for h = 1, #side_indices do
			held[h] = held[h] + (changes[h][s] or 0)
			hand[h][s] = (hand[h][s] or 0) + held[h]
			wrist[h][s] = wrist[h][s] or 0
			total = total + hand[h][s] + wrist[h][s]
		end
		while i <= n and ticks[i] == s do
			local h = groups[columns[i]] ---@type integer
			local demand = hand[h][s] * (chords[i] > 1 and 1.25 or 1) ---@type number
			fh = fh + prior_h[h] * demand
			fw = fw + prior_w[h] * wrist[h][s]
			fg = fg + general * demand
			peaks[i] = prior_w[h] * demand
			transfer = transfer + peaks[i] * (1 - jack[i])
			i = i + 1
		end
		for h = 1, #side_indices do
			prior_h[h] = dh * prior_h[h] + (1 - dh) * hand[h][s]
			prior_w[h] = dw * prior_w[h] + (1 - dw) * wrist[h][s]
		end
		general = dg * general + (1 - dg) * total
	end
	table.sort(peaks)
	local pos = 1 + (n - 1) * .95
	local lo = floor(pos)
	local peak = peaks[lo] + (peaks[min(lo + 1, n)] - peaks[lo]) * (pos - lo)
	for b = 1, 2 do shares[b] = shares[b] / judges end
	return (fh + fg / 3 + .25 * transfer) / n, fw / n + .1 * peak, shares
end

return fatigue
