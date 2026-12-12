local Icon = require("sea.shared.http.components.Icon")

local test = {}

---@param t testing.T
function test.renders_stroked_svg(t)
	for _, name in ipairs({"search", "code-xml", "download", "link-2", "arrow-right", "check", "chevron-down", "eye", "eye-off", "book-text"}) do
		local html = Icon(name)

		t:ne(html:find([[<svg ]], 1, true), nil, name)
		t:ne(html:find([[stroke="currentColor"]], 1, true), nil, name)
		t:ne(html:find([[class="lucide-icon"]], 1, true), nil, name)
	end
end

---@param t testing.T
function test.extra_class_and_attrs(t)
	local html = Icon("copy", nil, [[x-show="!copied"]])

	t:ne(html:find([[x-show="!copied"]], 1, true), nil)
	t:ne(html:find([[class="lucide-icon"]], 1, true), nil)

	local html2 = Icon("chevron-down", "site-header__chevron")

	t:ne(html2:find([[class="lucide-icon site-header__chevron"]], 1, true), nil)
end

---@param t testing.T
function test.filled_brand_icon(t)
	local html = Icon("discord")

	t:ne(html:find([[fill="currentColor"]], 1, true), nil)
	t:eq(html:find([[stroke="currentColor"]], 1, true), nil)
end

---@param t testing.T
function test.unknown_icon_errors(t)
	local ok = pcall(Icon, "definitely-not-an-icon")

	t:eq(ok, false)
end

return test
