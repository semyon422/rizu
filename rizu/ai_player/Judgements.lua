local InputMode = require("chart.core.InputMode")
local V1 = require("rizu.engine.ScoreEngine.scores.OsuManiaV1Score")
local V2 = require("rizu.engine.ScoreEngine.scores.OsuManiaV2Score")
local Wife = require("rizu.engine.ScoreEngine.scores.EtternaAccuracy")
local Quaver = require("rizu.engine.ScoreEngine.scores.QuaverScore")
local Iidx = require("rizu.engine.ScoreEngine.scores.IidxScore")
local LR = require("rizu.engine.ScoreEngine.scores.LunaticRaveScore")

-- Absolute head windows in ms. The V2 release scale is 1.5.
local edges = {4, 8, 12, 13.5, 15.5, 20, 24, 28, 32, 34.5, 38.5, 44, 50, 56, 64, 67.5, 71.5, 97.5, 101.5, 121.5, 125.5, 180, 256}
local miss = #edges + 2 -- overflow, then explicit miss
local ods = {0, 2, 4, 6, 8, 8.5, 9, 10}
local J = {widths = {heads = miss - 1, tails = miss - 1, drops = 1, skipped = 1,
	taps = miss - 1, holds = 8 + #ods, sphere = 1}}

---@class rizu.ai_player.Outcome
---@field n number
---@field m number
---@field rates table<string, number[]>

---@return number[]
local function empty()
	local a = {} ---@type number[]
	for i = 1, miss do a[i] = 0 end
	return a
end

---@param counts number[]
---@param total number
---@return number[]
local function survival(counts, total)
	local sum = 0 ---@type number
	for i = miss, 2, -1 do
		sum = sum + counts[i]
		counts[i] = sum / total
	end
	assert(sum + counts[1] == total)
	table.remove(counts, 1)
	return counts
end

-- Preserve the actual joint head/release decisions where separate histograms lose them.
---@param n integer
---@param mode string
---@return rizu.ScoreSystem[]
local function holdSystems(n, mode)
	local systems = {Quaver(), Iidx()} ---@type rizu.ScoreSystem[]
	for rank = 0, 4 do table.insert(systems, LR(rank)) end
	for _, od in ipairs(ods) do table.insert(systems, V1(od)) end
	for _, s in ipairs(systems) do s:load({notes_count = n, judges_count = 2 * n, inputmode = mode}) end
	return systems
end

---@param notes rizu.ai_player.Note[]
---@param hits rizu.library.ChartplayHits
---@param judges integer
---@param normal number?
---@return rizu.ai_player.Outcome
function J.measure(notes, hits, judges, normal)
	local n, m = #notes, judges - #notes
	local heads, tails, taps = empty(), empty(), empty()
	local holds = m > 0 and holdSystems(m, hits.inputmode) or {}
	local wife = Wife(4)
	local order, seen = {}, {} ---@type integer[], table<integer, rizu.LogicNoteChange>
	for _, e in ipairs(hits.events) do
		wife:receive(e)
		if e.type == "hold" then
			for _, s in ipairs(holds) do s:receive(e) end
		end
		local action = V2.events[e.type][e.old_state][e.new_state]
		if action == "hit" or action == "miss" then
			local tail = e.old_state ~= "clear"
			local k = miss
			if action == "hit" then
				k = 1
				local dt = math.abs(e.delta_time)
				while edges[k] and dt > edges[k] * (tail and 1.5 or 1) / 1000 do k = k + 1 end
				-- V2 caps a recovered tail at meh.
				if e.old_state == "startMissedPressed" then k = math.max(k, 20) end
			end
			if tail then
				tails[k] = tails[k] + 1
			else
				assert(not seen[e.index])
				seen[e.index] = e
				table.insert(order, e.index)
				heads[k] = heads[k] + 1
				if e.type == "tap" then taps[k] = taps[k] + 1 end
			end
		end
	end
	assert(#order == n)
	table.sort(order)
	local inputs = InputMode(hits.inputmode):getInputs()
	local lanes = {} ---@type table<string, integer[]>
	for _, input in ipairs(inputs) do lanes[input] = {} end
	for i, note in ipairs(notes) do table.insert(lanes[inputs[note.column]], i) end
	for i = n, 1, -1 do
		local head = seen[order[i]]
		local index = assert(table.remove(lanes[head.column]))
		assert((head.type == "hold") == (notes[index].end_time ~= nil))
	end
	local rates = {heads = survival(heads, n)} ---@type table<string, number[]>
	if normal and normal >= 0 and normal < math.huge then rates.sphere = {normal} end
	if n > m then rates.taps = survival(taps, n - m) end
	if m > 0 then
		rates.tails = survival(tails, m)
		rates.drops = {(wife.holds_let_go + wife.holds_missed) / m}
		rates.skipped = {(n - wife.notes) / m}
		local losses = {} ---@type number[]
		for i, s in ipairs(holds) do
			losses[i] = 1 - (s --[[@as rizu.IAccuracySource]]):getAccuracy()
		end
		-- Quaver floors at zero only after adding taps and holds together.
		local q = holds[1]
		losses[1] = 1 - assert(q.judge_accuracy):get(assert(q.judge_counter).judges)
		-- IIDX deactivates charge tails after a bad head.
		losses[#holds + 1] = assert(holds[2].judge_counter).total / m - 1
		rates.holds = losses
	end
	return {n = n, m = m, rates = rates}
end

-- Integrate a step function over each interval, assuming uniform timing inside a bin.
---@param rates number[]
---@param windows number[]
---@param weights number[]
---@return number
local function weighted(rates, windows, weights)
	local value = weights[#weights] ---@type number
	for i = 1, #weights - 1 do
		local ms = windows[i] * 1000
		local k = 1
		while edges[k] and edges[k] < ms do k = k + 1 end
		local lo, hi = edges[k - 1] or 0, edges[k] or 300
		local a = rates[k - 1] or 1
		local within = 1 - a + (a - rates[k]) * math.min(1, (ms - lo) / (hi - lo))
		value = value + within * (weights[i] - weights[i + 1])
	end
	return value / weights[1]
end

---@param o rizu.ai_player.Outcome
---@param od number
---@return number
function J.v2(o, od)
	local s = V2(od)
	local h = weighted(o.rates.heads, assert(s.judge_windows).windows, assert(s.judge_accuracy).weights)
	local t = o.m > 0 and weighted(o.rates.tails, assert(s.judge_windows).windows, assert(s.judge_accuracy).weights) or 0
	return (h * o.n + t * o.m) / (o.n + o.m)
end

---@param o rizu.ai_player.Outcome
---@param judge integer
---@return number
function J.wife(o, judge)
	local s, r = Wife(judge), o.rates
	local points, prev = 0, 1 ---@type number, number
	for k, rate in ipairs(r.heads) do
		local dt = ((edges[k - 1] or 0) + (edges[k] or 300)) / 2000
		points = points + (prev - rate) * s:getPoints(dt)
		prev = rate
	end
	local drops = o.m > 0 and o.m * r.drops[1] or 0
	local skipped = o.m > 0 and math.min(o.m * r.skipped[1], drops, prev * o.n) or 0
	points = points * o.n + (prev * o.n - skipped) * s.missWeight + drops * s.holdDropWeight
	return math.max(0, points / (math.max(1e-9, o.n - skipped) * s.maxPoints))
end

---@param o rizu.ai_player.Outcome
---@param scoring rizu.engine.scoring.Scoring
---@return number?
function J.accuracy(o, scoring)
	local name, v = scoring.timings.name, scoring.timings.data
	local r = o.rates
	if scoring:isNormalscore() then return r.sphere and r.sphere[1] end
	if o.m > 0 and not r.tails then return end
	if name == "etternaj" then return J.wife(o, v) end
	if name == "osuod" and assert(scoring.subtimings).data == 2 then return J.v2(o, v) end

	local score = assert(scoring:createScoreSystems())[1]
	local weights = score.judge_accuracy and score.judge_accuracy.weights or {2, 1, 0}
	local taps = o.n - o.m
	local tap = weighted(r.taps or r.heads, assert(score.judge_windows).windows, weights)
	if o.m == 0 then return math.max(0, tap) end
	local losses = r.holds
	local loss, count = 0, o.m ---@type number, number
	if name == "quaver" then
		loss, count = losses[1], 2 * o.m
	elseif name == "iidx" then
		loss, count = losses[2], (1 + losses[#losses]) * o.m
	elseif name == "bmsrank" then
		loss = losses[3 + v]
	elseif name == "osuod" then
		-- Interpolate V1 joint hold losses between the measured ODs.
		local k = 2
		while ods[k] < v do k = k + 1 end
		local fraction = (v - ods[k - 1]) / (ods[k] - ods[k - 1])
		loss = losses[6 + k] * (1 - fraction) + losses[7 + k] * fraction
	else
		return
	end
	return math.max(0, (tap * taps + (1 - loss) * count) / (taps + count))
end

return J
