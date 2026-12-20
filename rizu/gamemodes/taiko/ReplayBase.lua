local ReplayBase = require("rizu.gameplay.ReplayBase")

---@class rizu.gamemodes.taiko.ReplayBase : rizu.gameplay.ReplayBase
---@operator call: rizu.gamemodes.taiko.ReplayBase
local TaikoReplayBase = ReplayBase + {}

TaikoReplayBase.mode = "taiko"
TaikoReplayBase.current_format = "rizu-taiko-1"
TaikoReplayBase.directory = "taiko"
TaikoReplayBase.max_event_id = 4

return TaikoReplayBase
