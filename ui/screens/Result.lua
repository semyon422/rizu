local Stub = require("ui.screens.Stub")

---@class ui.screens.Result : ui.screens.Stub
---@operator call: ui.screens.Result
local Result = Stub + {}

Result.title = "Result"
Result.draw_over_next_screen = true

return Result
