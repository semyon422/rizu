local ReplayBase = require("rizu.gameplay.ReplayBase")

---@class rizu_taiko.ReplayBase : rizu.gameplay.ReplayBase
---@operator call: rizu_taiko.ReplayBase
local TaikoReplayBase = ReplayBase + {}

TaikoReplayBase.mode = "taiko"
TaikoReplayBase.current_format = "rizu-taiko-1"
TaikoReplayBase.directory = "taiko"
TaikoReplayBase.max_event_id = 4

return TaikoReplayBase
