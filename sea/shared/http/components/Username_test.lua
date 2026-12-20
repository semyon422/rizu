local Username = require("sea.shared.http.components.Username")

local test = {}

---@param t testing.T
function test.escapes_html_in_name(t)
	local html = Username({name = [[<svg onload="alert(1)">]]})

	t:eq(html:find("<svg", 1, true), nil)
	t:ne(html:find("&lt;svg onload=&quot;alert(1)&quot;&gt;", 1, true), nil)
end

---@param t testing.T
function test.escapes_html_in_name_with_url(t)
	local html = Username({name = [[<script>alert(1)</script>]]}, "/users/1")

	t:eq(html:find("<script>", 1, true), nil)
	t:ne(html:find("&lt;script&gt;alert(1)&lt;/script&gt;", 1, true), nil)
end

---@param t testing.T
function test.escapes_quotes_in_url(t)
	local html = Username({name = "x"}, [[/users/1" onclick="alert(1)]])

	t:eq(html:find([[onclick="]], 1, true), nil)
	t:ne(html:find("&quot;", 1, true), nil)
end

---@param t testing.T
function test.plain_name_unchanged(t)
	local html = Username({name = "a & b"}, "/users/2")

	t:ne(html:find("<strong>a &amp; b</strong>", 1, true), nil)
	t:ne(html:find([[href="/users/2"]], 1, true), nil)
end

return test
