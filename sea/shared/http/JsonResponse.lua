local json = require("web.json")

local JsonResponse = {}

---@param res web.IResponse
---@param data table
function JsonResponse.send(res, data)
	local body = json.encode(data)
	res.headers:set("Content-Type", "application/json")
	res:set_length(#body)
	res:send(body)
end

---@param res web.IResponse
---@param status integer
---@param code string
---@param message string
function JsonResponse.error(res, status, code, message)
	res.status = status
	JsonResponse.send(res, {error = {code = code, message = message}})
end

return JsonResponse
