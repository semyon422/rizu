local ResendEmailSender = require("sea.access.ResendEmailSender")
local json = require("web.json")

local test = {}

---@param t testing.T
function test.send(t)
	local sender = ResendEmailSender({api_key = "private-key", from = "Rizu <sender@example.invalid>"})
	local original = package.loaded["resty.shell"]
	local command, input = "", ""
	local response = '{"id":"message-id"}'
	package.loaded["resty.shell"] = {
		run = function(args, stdin)
			command, input = table.concat(args, " "), stdin
			return true, response
		end,
	}
	local sent = sender:send("player@example.invalid", "private-code")
	response = '{"error":"rejected"}'
	local rejected = sender:send("player@example.invalid", "private-code")
	package.loaded["resty.shell"] = original

	t:assert(sent)
	t:assert(not rejected)
	t:assert(command:find("https://api.resend.com/emails", 1, true))
	t:assert(not command:find("private-", 1, true))
	t:assert(input:find("Authorization: Bearer private-key", 1, true))
	local data = json.decode(json.decode(assert(input:match("data%-raw = (.-)\n"))))
	t:eq(data.from, sender.from)
	t:eq(data.to[1], "player@example.invalid")
	t:assert(data.text:find("private-code", 1, true))
end

return test
