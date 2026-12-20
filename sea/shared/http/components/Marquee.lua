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

---@param items string[]
---@param class? string extra class(es) on the outer element, e.g. "marquee--gold"
---@return string
return function(items, class)
	local parts = {}
	table.insert(parts, ([[<div class="marquee%s" aria-hidden="true"><div class="marquee-track">]]):format(class and (" " .. class) or ""))

	-- Four copies so the -50% marquee loop is seamless at any item count.
	for _ = 1, 4 do
		for _, item in ipairs(items) do
			table.insert(parts, ([[<span class="marquee-item"><span>%s</span><span class="marquee-sep" aria-hidden="true">◆</span></span>]]):format(html_escape(item)))
		end
	end

	table.insert(parts, "</div></div>")
	return table.concat(parts)
end
