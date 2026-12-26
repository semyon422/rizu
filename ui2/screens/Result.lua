local Stub = require("ui2.screens.Stub")

---@class ui2.screens.Result : ui2.screens.Stub
---@operator call: ui2.screens.Result
local Result = Stub + {}

Result.title = "Result"
Result.draw_over_next_screen = true

return Result
