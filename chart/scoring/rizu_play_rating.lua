-- The accuracy response of a Rizu Difficulty play rating, tuned to osu!mania V2 at OD8.5.

local rizu_play_rating = {}

local xs = {0.8, 0.88, 0.93, 0.96, 0.99, 1}
local ys = {0, 0.3, 0.75, 1, 1.1, 1.2}

---@param accuracy number 0..1, osu!mania V2 accuracy
---@return number
function rizu_play_rating.multiplier(accuracy)
	if accuracy <= xs[1] then
		return 0
	end
	if accuracy >= xs[#xs] then
		return ys[#ys]
	end
	local i = 1
	while i < #xs - 1 and accuracy > xs[i + 1] do
		i = i + 1
	end
	return ys[i] + (accuracy - xs[i]) * (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i])
end

---@param accuracy number osu!mania V2 accuracy
---@param difficulty number? Rizu Difficulty, nil for keymodes it does not rate
---@return number
function rizu_play_rating.rate(accuracy, difficulty)
	if not difficulty then
		return 0
	end
	return difficulty * rizu_play_rating.multiplier(accuracy)
end

return rizu_play_rating
