local buffer = require("string.buffer")
local json = require("json")
local zlib = require("zlib")
local Difficulty = require("rizu.library.RizuDifficulty")
local Hits = require("rizu.library.repos.ChartplayHitsRepo")
local J = require("rizu.ai_player.Judgements")
local Model = require("rizu.ai_player.Model")
local Fit = require("rizu.ai_player.Fit")
local features = require("rizu.ai_player.Features")

---@class rizu.ai_player.Cache
---@field x number[]
---@field scores table<string, rizu.ai_player.Outcome>
---@field excluded boolean?

local Training = {}
local directory = ("userdata/ai_player/v2-%d-%d"):format(Difficulty.version, Hits.hits_version)
local query = [[
SELECT d.inputmode, p.id, p.hash, p."index", p.created_at, p.modifiers, p.rate, p.replay_hash, p.accuracy,
       m.artist, m.title, d.notes_count, d.judges_count, CAST(d.notes_preview AS BLOB) AS preview
FROM chartplays p
JOIN chartdiffs d USING (hash, "index", modifiers, rate, mode)
LEFT JOIN chartmetas m USING (hash, "index")
JOIN chartplay_hits h ON h.chartplay_id=p.id AND h.version=?
    AND h.inputmode=d.inputmode AND h.notes_count=d.notes_count
WHERE p.user_id=1 AND p.mode=0 AND d.inputmode=? AND p.pass=1 AND p.pause_count=0
    AND p.tap_only=0 AND p.custom=0
    AND p.columns_order IS NULL AND d.custom_user_id IS NULL
    AND p.rate BETWEEN 10 AND 10000 AND length(CAST(d.notes_preview AS BLOB))>=3
ORDER BY p.id
]]

-- Exclude plays with at least 5% of heads in runs of eight fast identical chords.
---@param notes rizu.ai_player.Note[]
local function vibro(notes)
	local last, mask, start, run, count = -math.huge, 0, 1, 0, 0
	local i = 1
	while i <= #notes do
		local first, current = i, 0
		local ms = math.floor(notes[i].time * 1000 + .5)
		repeat
			current = bit.bor(current, bit.lshift(1ULL, notes[i].column - 1))
			i = i + 1
		until not notes[i] or math.floor(notes[i].time * 1000 + .5) - math.floor(notes[i - 1].time * 1000 + .5) >= 3
		if mask ~= current or ms - last > 90 then start, run = first, 0 end
		run, last, mask = run + 1, ms, current
		if run >= 8 and bit.band(mask, mask - 1) ~= 0 then
			count = count + i - (run == 8 and start or first)
		end
	end
	return count >= #notes * .05
end

---@param fs fs.IFilesystem
---@param path string
---@return rizu.ai_player.Cache?
local function cached(fs, path)
	local data = fs:read(path)
	if data and data:sub(1, 8) == ("%08x"):format(zlib.crc32(nil, data:sub(9))) then
		local ok, value = pcall(buffer.decode, data:sub(9))
		if ok then return value end
	end
end

---@param hits rizu.library.repos.ChartplayHitsRepo
---@param row rdb.Row
---@param chart rizu.ai_player.Cache?
---@return rizu.ai_player.Cache
local function extract(hits, row, chart)
	local notes = Model.notes(row.preview, tonumber(row.rate) / 1000, row.inputmode)
	local judges = #notes
	for _, note in ipairs(notes) do if note.end_time then judges = judges + 1 end end
	assert(#notes == row.notes_count and judges == row.judges_count)
	if not chart then
		if vibro(notes) then return {excluded = true, x = {}, scores = {}} end
		chart = {x = features(notes, row.inputmode), scores = {}}
	end
	local events = assert(hits:getHits(assert(tonumber(row.id))))
	chart.scores[row.replay_hash] = J.measure(notes, events, judges, tonumber(row.accuracy))
	return chart
end

---@param value string?
---@return string
local function normalize(value)
	return (value or ""):lower():gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
end

---@param db rizu.library.Database
---@param mode string
---@param previous rizu.ai_player.Parameters?
---@param progress fun(stage: rizu.library.TaskStage, i: integer, n: integer)
---@return string?
local function train(db, mode, previous, progress)
	local fs, hits = db.fs, Hits(db.models)
	local dir = mode == "4key" and directory or directory .. "-" .. mode
	assert(fs:createDirectory(dir), "Cannot create AI Player cache")
	local rows = db.db:query(query, {Hits.hits_version, mode})
	local plays, seen, parent = {}, {}, {} ---@type rizu.ai_player.Play[], table<string, boolean>, table<string, string>
	local function root(key)
		parent[key] = parent[key] or key
		while parent[key] ~= key do key = parent[key] end
		return key
	end
	local hashes = {} ---@type string[]
	for i, r in ipairs(rows) do
		if i == 1 or i % 20 == 0 then progress("player_features", i - 1, #rows) end
		if r.hash:match("^%x+$") and r.replay_hash and not seen[r.replay_hash] then
			local path = ("%s/%s-%d-%d-%d-%d-%d-%08x"):format(dir, r.hash, r.index, r.rate,
				zlib.crc32(nil, r.modifiers), r.notes_count, r.judges_count, zlib.crc32(nil, r.preview))
			local chart = cached(fs, path)
			if not chart or not chart.excluded and not chart.scores[r.replay_hash] then
				local ok, result = pcall(extract, hits, r, chart)
				if ok then
					chart = result
					local data = buffer.encode(chart)
					assert(fs:write(path, ("%08x"):format(zlib.crc32(nil, data)) .. data))
				end
			end
			local score = chart and chart.scores[r.replay_hash]
			if chart and score then
				seen[r.replay_hash] = true
				local artist, title = normalize(r.artist), normalize(r.title)
				if artist ~= "" and title ~= "" then parent[root(artist .. "\0" .. title)] = root(r.hash) end
				table.insert(hashes, r.hash)
				table.insert(plays, {x = chart.x, outcome = score, stamp = assert(tonumber(r.created_at)),
					family = 0})
			end
		end
	end
	local families, n = {}, 0 ---@type table<string, integer>, integer
	for i, hash in ipairs(hashes) do
		local key = root(hash)
		if not families[key] then
			n = n + 1
			families[key] = n
		end
		plays[i].family = families[key]
	end
	if #plays < 60 or n < 10 then return end
	local model = Fit.train(plays, previous, function(i, total) progress("player_fit", i, total) end)
	local data = json.encode(model)
	assert(Model.decode(data), "Invalid AI Player fit")
	assert(fs:write(Model.path(mode), data))
	return data
end

---@param db rizu.library.Database
---@param previous table<string, rizu.ai_player.Parameters>?
---@param progress fun(stage: rizu.library.TaskStage, i: integer, n: integer)
---@return table<string, string>
function Training.run(db, previous, progress)
	local results = {} ---@type table<string, string>
	if previous then
		for mode, model in pairs(previous) do
			results[mode] = train(db, mode, model, progress)
		end
	else
		for _, row in ipairs(db.db:query("SELECT DISTINCT inputmode FROM chartplay_hits")) do
			local mode = row.inputmode
			if Difficulty.layouts[mode] then results[mode] = train(db, mode, nil, progress) end
		end
	end
	if not next(results) then
		error("AI Player needs 60 verified passes across 10 songs in a single keymode.", 0)
	end
	return results
end

return Training
