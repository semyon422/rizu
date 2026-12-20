local ReplayBase = require("rizu.gameplay.ReplayBase")

---@class rizu.gamemodes.catch.ReplayBase : rizu.gameplay.ReplayBase
---@operator call: rizu.gamemodes.catch.ReplayBase
local CatchReplayBase = ReplayBase + {}

CatchReplayBase.mode = "catch"
CatchReplayBase.current_format = "rizu-catch-1"
CatchReplayBase.directory = "catch"
CatchReplayBase.max_event_id = 6

return CatchReplayBase
