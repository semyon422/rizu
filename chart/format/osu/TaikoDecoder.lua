local Objects = require("chart.format.osu.Objects")
local bit = require("bit")
local SliderTiming = require("chart.format.osu.SliderTiming")

---@class chart.osu.TaikoObject
---@field time number
---@field end_time number
---@field kind "note"|"roll"|"spinner"
---@field color "don"|"kat"
---@field big boolean
---@field target integer
---@field tick_interval number?
---@field kiai boolean
---@field sounds {[1]: string, [2]: number}[]

local TaikoDecoder = {}

---@param osu chart.osu.Osu
---@param chart chart.Chart
---@param layer chart.AbsoluteLayer
---@param visual chart.Visual
function TaikoDecoder.decode(osu, chart, layer, visual)
	local raw = osu.rawOsu
	assert(tonumber(raw.General.Mode) == 1, "Taiko prototype: only native Mode=1 charts are supported.")
	chart.data.overall_difficulty = assert(tonumber(raw.Difficulty.OverallDifficulty))
	assert(chart.data.overall_difficulty >= 0 and chart.data.overall_difficulty <= 10, "Taiko prototype: invalid OD.")
	assert(#raw.HitObjects > 0 and #raw.HitObjects <= 100000, "Taiko prototype: invalid object count.")
	local od = chart.data.overall_difficulty
	local hp, cs = tonumber(raw.Difficulty.HPDrainRate), tonumber(raw.Difficulty.CircleSize)
	assert(hp and hp >= 0 and hp <= 10 and cs and cs >= 0 and cs <= 10, "Taiko: invalid HP or CS.")
	chart.data.hp_drain_rate = hp
	local objects = raw.HitObjects
	local drain = math.floor((objects[#objects].time - objects[1].time - raw.Events.break_time) / 1000)
	local density = drain > 0 and math.min(16, #objects * 8 / drain) or 16
	local stars = (hp + cs + od + density) / 38 * 5
	-- Stable uses Math.Round with ties to even.
	chart.data.peppy_stars = stars % 2 == 0.5 and math.floor(stars) or math.floor(stars + 0.5)
	local point_index, beat, kiai = 1, 500, false
	local previous = -math.huge
	local action_budget = 0
	for i, object in ipairs(raw.HitObjects) do
		local time = object.time / 1000
		assert(time == time and math.abs(time) < math.huge and time >= previous, "Taiko prototype: invalid or unordered times.")
		previous = time
		while raw.TimingPoints[point_index] and raw.TimingPoints[point_index].offset <= object.time do
			---@type chart.osu.ControlPoint
			local point = raw.TimingPoints[point_index]
			if point.beatLength > 0 then beat = point.beatLength end
			kiai = point.kiai
			point_index = point_index + 1
		end
		---@type chart.osu.TaikoObject
		local result = {
			time = time, end_time = time, kind = "note", target = 1, kiai = kiai,
			color = bit.band(object.soundType, 10) ~= 0 and "kat" or "don",
			big = bit.band(object.soundType, 4) ~= 0, sounds = {},
		}
		if bit.band(object.type, 2) ~= 0 then
			result.kind = "roll"
			local timing = SliderTiming(time, assert(object.length), assert(object.repeatCount),
				assert(tonumber(raw.Difficulty.SliderMultiplier)), assert(tonumber(raw.Difficulty.SliderTickRate)),
				raw.TimingPoints, raw.format_version)
			result.end_time = timing.end_time
			local rate = tonumber(raw.Difficulty.SliderTickRate)
			local triplets = raw.format_version >= 8 and (rate == 3 or rate == 6 or rate == 1.5)
			local interval = beat / (triplets and 6 or 8)
			if raw.format_version < 8 then interval = 100000 * tonumber(raw.Difficulty.SliderMultiplier) / timing.velocity / 8 end
			assert(interval > 0 and interval < math.huge, "Taiko: invalid roll interval.")
			while interval < 60 do interval = interval * 2 end
			while interval > 120 do interval = interval / 2 end
			result.tick_interval = interval / 1000
			local next_object = objects[i + 1]
			local endpoint = not next_object or next_object.time > result.end_time * 1000 + 2 * math.floor(interval)
			local span = (result.end_time - time) * 1000 + (endpoint and math.floor(interval) or 0)
			result.target = math.max(1, math.ceil(span / interval - 1e-9))
		elseif bit.band(object.type, 8) ~= 0 then
			result.kind = "spinner"
			result.end_time = assert(object.endTime) / 1000
			local rotations = math.floor((object.endTime - object.time) / 1000 * (5 + (od - 5) * (od < 5 and 0.4 or 0.5)))
			result.target = math.max(1, math.floor(rotations * 1.65)) + 1
		else
			assert(bit.band(object.type, 1) ~= 0, "Taiko prototype: unsupported object type.")
		end
		if result.kind ~= "note" then
			local duration = result.end_time - time
			assert(duration > 0 and duration < math.huge, "Taiko prototype: invalid interval duration.")
			assert(result.target <= 10000, "Taiko prototype: interval hit budget exceeded.")
		end
		action_budget = action_budget + (result.kind == "note" and (result.big and 4 or 2) or result.target * 2)
		assert(action_budget <= 200000, "Taiko prototype: total action budget exceeded.")
		local proto = osu.protoNotes[i]
		if proto then
			for _, sound in ipairs(proto.sounds) do
				result.sounds[#result.sounds + 1] = {sound.name, sound.volume / 100}
			end
		end
		Objects.insert(chart, layer, visual, "taiko", result)
	end
end

return TaikoDecoder
