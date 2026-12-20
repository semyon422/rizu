local ReplayBase = require("rizu.gameplay.ReplayBase")

---@class rizu.gamemodes.osu.ReplayBase : rizu.gameplay.ReplayBase
---@operator call: rizu.gamemodes.osu.ReplayBase
local AimReplayBase = ReplayBase + {}

AimReplayBase.mode = "osu"
AimReplayBase.current_format = "rizu-aim-score-1"
AimReplayBase.directory = "aim"

---Id 0 is pointer movement, the buttons carry the pointer position too.
---@param event rizu.VirtualInputEvent
---@return boolean
function AimReplayBase:isValidEvent(event)
	return true
end

return AimReplayBase
