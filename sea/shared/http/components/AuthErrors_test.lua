local AuthErrors = require("sea.shared.http.components.AuthErrors")

local test = {}

---@param t testing.T
function test.empty_when_no_errors(t)
	t:eq(AuthErrors(nil), "")
	t:eq(AuthErrors({}), "")
end

---@param t testing.T
function test.renders_and_escapes_errors(t)
	local html = AuthErrors({"One", [[<script>alert(1)</script>]]})

	t:ne(html:find([[<div class="auth-v2__errors" role="alert">]], 1, true), nil)
	t:ne(html:find("<p>One</p>", 1, true), nil)
	t:eq(html:find("<script>", 1, true), nil)
	t:ne(html:find("&lt;script&gt;", 1, true), nil)
	t:ne(html:find("</div>", 1, true), nil)
end

return test
