local utf8 = require("utf8")

---@param font love.Font
---@param text string
---@param max_width number
---@return string
local function fitText(font, text, max_width)
	if font:getWidth(text) <= max_width then
		return text
	end
	while #text > 0 and font:getWidth(text .. "…") > max_width do
		text = string.sub(text, 1, utf8.offset(text, -1) - 1)
	end
	return text .. "…"
end

return fitText
