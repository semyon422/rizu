local AuthField = require("sea.shared.http.components.AuthField")

local test = {}

---@param t testing.T
function test.renders_text_field(t)
	local html = AuthField({
		id = "auth-email",
		label = "Email",
		name = "email",
		type = "email",
		autocomplete = "email",
		placeholder = "player@rizu.su",
		value = "a@b.su",
		icon = "at-sign",
	})

	t:ne(html:find([[<label class="auth-v2__label" for="auth-email">Email</label>]], 1, true), nil)
	t:ne(html:find([[<input id="auth-email" class="auth-v2__input" type="email" name="email" autocomplete="email" placeholder="player@rizu.su" required value="a@b.su" />]], 1, true), nil)
	t:eq(html:find("auth-v2__eye-button", 1, true), nil)
end

---@param t testing.T
function test.renders_password_toggle(t)
	local html = AuthField({
		id = "auth-password",
		label = "Password",
		name = "password",
		type = "password",
		autocomplete = "current-password",
		placeholder = "••••••",
		icon = "key",
		toggle = "showPassword",
		toggle_label = "password",
	})

	t:ne(html:find([[:type="showPassword ? 'text' : 'password'"]], 1, true), nil)
	t:ne(html:find([[aria-label="Show password"]], 1, true), nil)
	t:ne(html:find([[@mousedown.prevent @click="showPassword = !showPassword; $nextTick(() => $el.previousElementSibling.focus())"]], 1, true), nil)
	t:ne(html:find([[x-show="!showPassword"]], 1, true), nil)
	t:ne(html:find([[x-show="showPassword" x-cloak]], 1, true), nil)
end

---@param t testing.T
function test.escapes_value(t)
	local html = AuthField({
		id = "auth-email",
		label = "Email",
		name = "email",
		value = [[x" onclick="alert(1)]],
	})

	t:eq(html:find([[onclick="]], 1, true), nil)
	t:ne(html:find("&quot;", 1, true), nil)
end

return test
