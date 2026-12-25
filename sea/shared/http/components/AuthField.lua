local Icon = require("sea.shared.http.components.Icon")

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

---@class sea.shared.http.components.AuthField.Config
---@field id string
---@field label string
---@field name string
---@field type? string
---@field autocomplete? string
---@field placeholder? string
---@field value? string
---@field icon? string
---@field toggle? string Alpine variable for the show-password toggle, e.g. "showPassword"
---@field toggle_label? string aria label base for the toggle, e.g. "password"

---@param config sea.shared.http.components.AuthField.Config
---@return string
return function(config)
	local toggle = config.toggle
	local toggle_label = config.toggle_label or "password"

	local value_attr = ""
	if config.value ~= nil then
		value_attr = ([[ value="%s"]]):format(html_escape(config.value))
	end

	local toggle_attr = ""
	if toggle then
		toggle_attr = ([[ :type="%s ? 'text' : 'password'"]]):format(toggle)
	end

	local eye_button = ""
	if toggle then
		eye_button = ([[<button type="button" class="auth-v2__eye-button" aria-label="Show %s" :aria-label="%s ? 'Hide %s' : 'Show %s'" @mousedown.prevent @click="%s = !%s; $nextTick(() => $el.previousElementSibling.focus())"><span x-show="!%s">%s</span><span x-show="%s" x-cloak>%s</span></button>]]):format(
			toggle_label, toggle, toggle_label, toggle_label, toggle, toggle, toggle, Icon("eye"), toggle, Icon("eye-off")
		)
	end

	return ([[<div class="auth-v2__field"><label class="auth-v2__label" for="%s">%s</label><div class="auth-v2__control"><span class="auth-v2__icon">%s</span><input id="%s" class="auth-v2__input" type="%s" name="%s" autocomplete="%s" placeholder="%s" required%s%s />%s</div></div>]]):format(
		html_escape(config.id),
		html_escape(config.label),
		Icon(config.icon or "key"),
		html_escape(config.id),
		html_escape(config.type or "text"),
		html_escape(config.name),
		html_escape(config.autocomplete or ""),
		html_escape(config.placeholder or ""),
		value_attr,
		toggle_attr,
		eye_button
	)
end
