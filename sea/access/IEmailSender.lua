local class = require("class")

---@class sea.IEmailSender
---@operator call: sea.IEmailSender
local IEmailSender = class()

---@param email string
---@param text string
---@return boolean
function IEmailSender:send(email, text) return false end

return IEmailSender
