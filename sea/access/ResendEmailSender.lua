local IEmailSender = require("sea.access.IEmailSender")
local json = require("web.json")
local brand = require("brand")

---@class sea.access.ResendEmailSender: sea.IEmailSender
---@operator call: sea.access.ResendEmailSender
local ResendEmailSender = IEmailSender + {}

---@param config {api_key: string, from: string}
function ResendEmailSender:new(config)
	self.api_key = config.api_key
	self.from = config.from
end

---@param email string
---@param text string
---@return boolean
function ResendEmailSender:send(email, text)
	---@type {run: fun(command: string[], stdin: string, timeout: integer): boolean?, string?}
	local shell = require("resty.shell")
	local body = json.encode({
		from = self.from,
		to = {email},
		subject = brand.name .. " password reset",
		text = text .. "\n\nEnter this code at " .. brand.url .. "/reset_password within 30 minutes. "
			.. "If you didn't request a reset, ignore this email.",
	})

	-- curl verifies TLS and reads both the key and the message from stdin, outside the process list.
	local input = "header = " .. json.encode("Authorization: Bearer " .. self.api_key)
		.. "\ndata-raw = " .. json.encode(body) .. "\n"
	local ok, response = shell.run({
		"curl", "--disable", "--silent", "--fail", "--max-time", "8",
		"--header", "Content-Type: application/json", "--config", "-", "https://api.resend.com/emails",
	}, input, 10000)
	local result = ok and response and json.decode_safe(response)
	return type(result) == "table" and type(result.id) == "string" and result.id ~= ""
end

return ResendEmailSender
