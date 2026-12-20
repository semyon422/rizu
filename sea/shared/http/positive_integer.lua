---@param value string
---@return integer?
return function(value)
	local n = value:match("^%d+$") and tonumber(value)
	if n and n > 0 and n <= 9007199254740991 then
		return n
	end
end
