local html_escape_entities = {
	["&"] = "&amp;",
	["<"] = "&lt;",
	[">"] = "&gt;",
	['"'] = "&quot;",
	["'"] = "&#039;",
}

---@param value string
---@return string
local function html_escape(value)
	return (value:gsub([=[["<>&']]=], html_escape_entities))
end

---@param errors string[]?
---@return string
return function(errors)
	if not errors or #errors == 0 then
		return ""
	end

	local parts = {[[<div class="auth-v2__errors" role="alert">]]}
	for _, err in ipairs(errors) do
		table.insert(parts, ([[<p>%s</p>]]):format(html_escape(err)))
	end
	table.insert(parts, "</div>")
	return table.concat(parts)
end
