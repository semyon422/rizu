local positive_integer = require("sea.shared.http.positive_integer")
local JsonResponse = require("sea.shared.http.JsonResponse")

---@param res web.IResponse
---@param leaderboards sea.Leaderboards
---@param value string
---@return sea.Leaderboard?
return function(res, leaderboards, value)
	local id = positive_integer(value)
	if not id then
		JsonResponse.error(res, 400, "invalid_leaderboard_id", "Leaderboard ID must be a positive integer")
		return
	end
	local lb = leaderboards:getLeaderboard(id)
	if not lb then
		JsonResponse.error(res, 404, "leaderboard_not_found", "Leaderboard does not exist")
		return
	end
	return lb
end
