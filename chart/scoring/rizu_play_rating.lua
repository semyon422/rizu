local rizu_play_rating = {}

---Estimated difficulty at 96% osu!mania V2 OD8.5, for the chart or one skillset.
---@param accuracy number Fraction from 0 to 1
---@param difficulty number?
---@return number
function rizu_play_rating.rate(accuracy, difficulty)
	if not difficulty or difficulty <= 0 or not (accuracy > 0) then
		return 0
	end
	-- Both losses include 0.1 percentage points so a perfect score stays finite.
	local loss = 100 - math.min(accuracy, 1) * 100 + 0.1
	local adjustment = 4 * math.log(4.1 / loss)
	return math.max(0, difficulty + math.min(adjustment, 2))
end

return rizu_play_rating
