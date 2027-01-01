local Model = require("rizu.ai_player.Model")
local J = require("rizu.ai_player.Judgements")

---@class rizu.ai_player.Play
---@field x number[]
---@field outcome rizu.ai_player.Outcome
---@field stamp number
---@field family integer

local Fit = {}
local dim = 55 -- intercept and 54 chart features

---@param n integer
---@return number[]
local function zeros(n)
	local a = {} ---@type number[]
	for i = 1, n do a[i] = 0 end
	return a
end

-- Cholesky solve in place. Ridge makes the normal matrix positive definite.
---@param a number[][]
local function factor(a)
	for i = 1, dim do
		local row = a[i]
		for j = 1, i do
			local v, other = row[j], a[j]
			for k = 1, j - 1 do v = v - row[k] * other[k] end
			if i == j then
				row[i] = math.sqrt(v)
			else
				row[j] = v / other[j]
			end
		end
	end
end

---@param a number[][]
---@param b number[]
local function solve(a, b)
	for i = 1, dim do
		local v = b[i] ---@type number
		for j = 1, i - 1 do v = v - a[i][j] * b[j] end
		b[i] = v / a[i][i]
	end
	for i = dim, 1, -1 do
		local v = b[i] ---@type number
		for j = i + 1, dim do v = v - a[j][i] * b[j] end
		b[i] = v / a[i][i]
	end
end

---@param plays rizu.ai_player.Play[]
---@param spec rizu.ai_player.Spec
---@param key string
---@return rizu.ai_player.Regression?
local function regression(plays, spec, key)
	local mean, std = zeros(dim - 1), zeros(dim - 1)
	local rows = {} ---@type rizu.ai_player.Play[]
	local latest = -math.huge ---@type number
	for _, r in ipairs(plays) do
		if r.outcome.rates[key] then
			table.insert(rows, r)
			latest = math.max(latest, r.stamp)
		end
	end
	local n = #rows
	if n == 0 then return end
	local prior, weights, target, z = {}, {}, {}, {} ---@type number[],number[],number[][],number[][]
	local total = 0 ---@type number
	local log = spec.loss == "log"
	for i, r in ipairs(rows) do
		local w = 2 ^ ((r.stamp - latest) / (86400 * spec.days)) ---@type number
		prior[i], total = w, total + w
		target[i] = {}
		for k, y in ipairs(r.outcome.rates[key]) do
			target[i][k] = log and math.log(y + .001) or y
		end
		for j, x in ipairs(r.x) do mean[j] = mean[j] + w * x end
	end
	for j = 1, dim - 1 do mean[j] = mean[j] / total end
	for i, r in ipairs(rows) do
		for j, x in ipairs(r.x) do std[j] = std[j] + prior[i] * (x - mean[j]) ^ 2 end
	end
	for j = 1, dim - 1 do std[j] = math.max(1e-6, math.sqrt(std[j] / total)) end
	for i, r in ipairs(rows) do
		local row = {1} ---@type number[]
		for j, x in ipairs(r.x) do row[j + 1] = math.max(-4, math.min(4, (x - mean[j]) / std[j])) end
		z[i], weights[i] = row, prior[i]
	end

	-- Each target shares the same factorization and robust play weights.
	local a, coef = {}, {} ---@type number[][], number[][]
	local width = J.widths[key]
	local errors, distance = zeros(n), zeros(n)
	for j = 1, dim do a[j] = zeros(dim) end
	for k = 1, width do coef[k] = zeros(dim) end
	for iteration = 1, 10 do
		for j = 1, dim do
			local row = a[j]
			for k = 1, j - 1 do row[k] = 0 end
			row[j] = j == 1 and 0 or spec.ridge * total
		end
		for i, x in ipairs(z) do
			distance[i] = 0
			for j = 1, dim do
				local w, row = weights[i] * x[j], a[j]
				for k = 1, j do row[k] = row[k] + w * x[k] end
			end
		end
		factor(a)
		for k, b in ipairs(coef) do
			for j = 1, dim do b[j] = 0 end
			for i, x in ipairs(z) do
				local w = weights[i] * target[i][k]
				for j = 1, dim do b[j] = b[j] + w * x[j] end
			end
			solve(a, b)
			if iteration < 10 then
				local sorted = {} ---@type number[]
				for i, x in ipairs(z) do
					local err = target[i][k]
					for j = 1, dim do err = err - x[j] * b[j] end
					errors[i] = math.abs(err)
					sorted[i] = errors[i]
				end
				table.sort(sorted)
				local median = (sorted[math.ceil(n / 2)] + sorted[math.floor(n / 2) + 1]) / 2
				local scale = math.max(median, log and .15 or .001)
				for i = 1, n do distance[i] = distance[i] + errors[i] / scale end
			end
		end
		local changed = false
		for i = 1, n do
			local weight = prior[i] / math.max(1, distance[i] / width)
			if weight ~= weights[i] then changed = true end
			weights[i] = weight
		end
		if not changed then break end
	end
	return {mean = mean, std = std, coef = coef}
end

---@param plays rizu.ai_player.Play[]
---@param spec rizu.ai_player.Spec
---@param tuning boolean?
---@return rizu.ai_player.Parameters
function Fit.fit(plays, spec, tuning)
	local models = {} ---@type table<string, rizu.ai_player.Regression>
	for _, key in ipairs({"heads", "tails", "drops", "skipped", "taps", "holds", "sphere"}) do
		if tuning and key == "taps" then break end
		models[key] = regression(plays, spec, key)
	end
	return {version = 2, count = #plays, loss = spec.loss, ridge = spec.ridge, days = spec.days, models = models}
end

---@param plays rizu.ai_player.Play[]
---@param test fun(r: rizu.ai_player.Play): boolean
local function split(plays, test)
	local train, held = {}, {} ---@type rizu.ai_player.Play[], rizu.ai_player.Play[]
	for _, r in ipairs(plays) do table.insert(test(r) and held or train, r) end
	return {train = train, held = held}
end

---@param plays rizu.ai_player.Play[]
---@param progress fun()
---@return rizu.ai_player.Spec
local function selectSpec(plays, progress)
	local splits = {} ---@type {train: rizu.ai_player.Play[], held: rizu.ai_player.Play[]}[]
	for f = 0, 2 do
		table.insert(splits, split(plays, function(r) return r.family % 3 == f end))
	end
	table.sort(plays, function(a, b) return a.stamp < b.stamp end)
	local middle = plays[1 + math.floor(#plays * .8)].stamp
	for _, fraction in ipairs({.6, .8}) do
		local start = plays[1 + math.floor(#plays * fraction)].stamp
		local block = split(plays, function(r) return r.stamp >= start end)
		if fraction == .6 then block.held = split(block.held, function(r) return r.stamp < middle end).held end
		if #block.train >= 20 and #block.held > 0 then table.insert(splits, block) end
	end
	local best, minimum = nil, math.huge ---@type rizu.ai_player.Spec?, number
	for _, loss in ipairs({"raw", "log"}) do
		for _, ridge in ipairs({.002, .02}) do
			for _, days in ipairs({180, 540, 10000000}) do
				local spec = {loss = loss, ridge = ridge, days = days} ---@type rizu.ai_player.Spec
				local grouped, chronological = 0, 0 ---@type number, number
				for i, block in ipairs(splits) do
					local model = Fit.fit(block.train, spec, true)
					local err = 0 ---@type number
					for _, r in ipairs(block.held) do
						local a = r.outcome
						local b = Model.predict(model, r.x, a.n, a.m)
						if a.m == 0 or b.rates.tails then
							err = err + math.abs(J.v2(a, 8.5) - J.v2(b, 8.5)) + math.abs(J.v2(a, 10) - J.v2(b, 10))
								+ math.abs(J.wife(a, 4) - J.wife(b, 4)) / 3 + math.abs(J.wife(a, 7) - J.wife(b, 7)) / 6
						end
					end
					err = err / #block.held
					if i <= 3 then grouped = grouped + err / 3 else chronological = chronological + err / (#splits - 3) end
				end
				local score = #splits == 3 and grouped or .35 * grouped + .65 * chronological
				if score < minimum then best, minimum = spec, score end
				progress()
			end
		end
	end
	return assert(best)
end

---@param plays rizu.ai_player.Play[]
---@param previous rizu.ai_player.Parameters?
---@param progress fun(i: integer, total: integer)
---@return rizu.ai_player.Parameters
function Fit.train(plays, previous, progress)
	local done, total = 0, previous and 1 or 13
	progress(done, total)
	local spec = previous or selectSpec(plays, function()
		done = done + 1
		progress(done, total)
	end)
	local model = Fit.fit(plays, spec)
	progress(total, total)
	return model
end

return Fit
