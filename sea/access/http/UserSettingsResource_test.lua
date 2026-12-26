local App = require("sea.app.App")
local UserResource = require("sea.access.http.UserResource")
local Users = require("sea.access.Users")
local User = require("sea.access.User")
local UserInsecure = require("sea.access.UserInsecure")
local UserRoles = require("sea.access.UserRoles")
local UserBadges = require("sea.access.UserBadges")
local UsersRepo = require("sea.access.repos.UsersRepo")
local BcryptPasswordHasher = require("sea.access.BcryptPasswordHasher")
local FakeEmailSender = require("sea.access.FakeEmailSender")
local LjsqliteDatabase = require("rdb.db.LjsqliteDatabase")
local ServerSqliteDatabase = require("sea.storage.server.ServerSqliteDatabase")
local Router = require("web.framework.router.Router")
local Request = require("web.http.Request")
local Response = require("web.http.Response")
local ExtendedSocket = require("web.socket.ExtendedSocket")
local StringSocket = require("web.socket.StringSocket")
local Sessions = require("web.framework.Sessions")
local Views = require("web.framework.page.Views")
local etlua = require("web.etlua")
local http_util = require("web.http.util")
local json = require("web.json")
local AuthResource = require("sea.access.http.AuthResource")
local AuthServerRemote = require("sea.access.remotes.AuthServerRemote")
local AuthCode = require("sea.access.AuthCode")
local Session = require("sea.access.Session")
local Recaptcha = require("web.framework.Recaptcha")
local BanchoServer = require("bancho.server.BanchoServer")
local BanchoConfig = require("bancho.config.BanchoConfig")
local Player = require("bancho.model.Player")
local SeaUserRepo = require("bancho.adapter.SeaUserRepo")
local digest = require("digest")

local test = {}

local function fixture()
	local db = ServerSqliteDatabase(LjsqliteDatabase())
	db.path = ":memory:"
	db:open()
	local repo = UsersRepo(db.models)
	local hasher = BcryptPasswordHasher()
	local sender = FakeEmailSender()
	local users = Users(repo, hasher, sender)
	local sessions = Sessions("sea", "settings-fixture-secret")
	local time = os.time()
	local views = Views(etlua.autoload(), "sea/shared/http/layout.etlua")
	local router = Router()
	local bancho = BanchoServer(BanchoConfig())
	local auth = AuthResource(sessions, users, views, bancho)
	auth:setRecaptcha(Recaptcha("fixture", "fixture", 0), false, false)
	-- Only these account/settings routes are exercised; the leaderboard,
	-- dan, activity and online dependencies are not used by them.
	local resource = UserResource(users, UserRoles(repo), UserBadges(repo),
		nil --[[@as sea.Leaderboards]], nil --[[@as sea.Dans]],
		nil --[[@as sea.UserActivityGraph]], views, nil --[[@as sea.UserConnections]], sessions, bancho)
	router:route({resource, auth})
	local app = {
		router = router,
		views = views,
		sessions = sessions,
		domain = {
			users = users,
			user_connections = {getOnlineCount = function() return 0 end},
		},
		getVersion = function() return "test" end,
		handleSession = App.handleSession,
	}
	---@cast app sea.App

	---@param name string
	---@return sea.User, string, sea.Session
	local function account(name)
		local values = UserInsecure()
		values.name, values.email, values.password = name, name .. "@example.invalid", "fixture-old-password"
		values.created_at, values.latest_activity = time, time
		local registered = assert(users:register(User(), "fixture-" .. name, time, values))
		return registered.user, "sea=" .. sessions:encode(registered.session), registered.session
	end

	---@param path string
	---@param method web.HttpMethod
	---@param cookie string?
	---@param fields table|string?
	---@param hx_request boolean?
	---@return web.Response, string
	local function request(path, method, cookie, fields, hx_request)
		local content, mime = "", "application/x-www-form-urlencoded"
		if type(fields) == "string" then
			content, mime = fields, "application/json"
		elseif fields then
			content = http_util.encode_query_string(fields)
		end
		local headers = ("Host: localhost\r\nContent-Type: %s\r\nContent-Length: %d\r\n"):format(mime, #content)
		if cookie then headers = headers .. "Cookie: " .. cookie .. "\r\n" end
		if hx_request then headers = headers .. "HX-Request: true\r\n" end
		local socket = StringSocket(method .. " " .. path .. " HTTP/1.1\r\n" .. headers .. "\r\n" .. content)
		local req = Request(ExtendedSocket(socket))
		assert(req:receive_headers())
		local output = StringSocket()
		local res = Response(ExtendedSocket(output))
		App.handleRequest(app, req, res, "127.0.0.1", 80)
		return res, assert(output.remainder:match("\r\n\r\n(.*)"))
	end

	local function remote()
		-- Exercise the server RPC object used in the real game's login flow.
		local connections = {heartbeat = function() end}
		local r = AuthServerRemote(users, sessions, connections --[[@as sea.UserConnections]])
		r.user, r.session = User(), Session()
		r.peer_id, r.ip = "fixture-peer", "fixture-game-ip"
		return r
	end

	---@param user_id integer
	---@return sea.AuthCode
	local function code(user_id)
		local v = AuthCode()
		v.user_id, v.type, v.ip = user_id, "password_reset", "fixture-recovery-ip"
		v.created_at, v.expires_at = time, time + 3600
		return repo:createAuthCode(v)
	end

	return {db = db, repo = repo, hasher = hasher, account = account, request = request,
		users = users, sessions = sessions, bancho = bancho, remote = remote, code = code, auth = auth, sender = sender}

end

---@param name string
local function settings_form(name)
	return {
		name = name,
		discord = "fixture-contact",
		activity_timezone = "0",
		country_code = "us",
		avatar_url = "https://example.invalid/avatar.png",
		banner_url = "https://example.invalid/banner.png",
		enable_gradient = "on",
		color_left = "#123456",
		color_right = "#abcdef",
	}
end

---@param t testing.T
---@param res web.Response
---@param location string
local function check_redirect(t, res, location)
	t:eq(res.status, 303)
	t:eq(res.headers:get("Location"), location)
	t:eq(res.headers:get("HX-Location"), nil)
end

---@param t testing.T
function test.signup_login_logout(t)
	local f = fixture()
	local fields = {email = "Player@Example.invalid", name = "Player", password = "private-password", confirm_password = "wrong"}
	local res, body = f.request("/register", "POST", nil, fields)
	t:assert(body:find("terms of use", 1, true))
	fields.agree_to_terms_of_use = "on"
	res, body = f.request("/register", "POST", nil, fields)
	t:assert(body:find("Passwords do not match", 1, true))
	t:assert(not body:find(fields.password, 1, true))
	t:eq(f.users:getUsersCount(), 0)
	fields.confirm_password = fields.password
	res = f.request("/register", "POST", nil, fields)
	check_redirect(t, res, "/")
	local cookie = assert(res.headers:get("Set-Cookie")):match("^[^;]+")
	local account = assert(f.repo:findUserInsecureByEmail("player@example.invalid"))
	t:eq(account.email, "player@example.invalid")
	local settings = "/users/" .. account.id .. "/settings"
	t:eq(f.request(settings, "GET", cookie).status, 200)
	res = f.request("/logout", "POST", cookie)
	check_redirect(t, res, "/")
	t:assert(assert(res.headers:get("Set-Cookie")):find("Max-Age=0", 1, true))
	t:eq(f.request(settings, "GET", cookie).status, 404)
	res, body = f.request("/login", "POST", nil, {email = fields.email, password = "wrong-password"})
	t:assert(body:find("Incorrect email or password", 1, true))
	t:assert(not body:find("wrong-password", 1, true))
	t:eq(res.headers:get("Set-Cookie"), nil)
	res = f.request("/login", "POST", nil, fields)
	check_redirect(t, res, "/")
	local next_cookie = assert(res.headers:get("Set-Cookie")):match("^[^;]+")
	t:eq(f.request(settings, "GET", next_cookie).status, 200)
	res = f.request("/logout", "POST", next_cookie, nil, true)
	t:eq(res.headers:get("HX-Redirect"), "/")
	t:eq(f.request(settings, "GET", next_cookie).status, 404)
	f.db:close()
end

---@param t testing.T
function test.json_login_and_signed_sessions(t)
	local f = fixture()
	local user, _, session = f.account("api")
	local path = "/api/v2/auth/login"
	t:eq(f.request(path, "POST", nil, "false").status, 400)
	local res, body = f.request(path, "POST", nil, '{"email":"api@example.invalid","password":42}')
	t:eq(json.decode(body).errors[1], "invalid_credentials")
	res, body = f.request(path, "POST", nil, '{"email":"API@example.invalid","password":"fixture-old-password"}')
	t:eq(res.headers:get("Content-Type"), "application/json")
	t:eq(res.headers:get("Cache-Control"), "no-store")
	local result = json.decode(body)
	t:eq(result.user.id, user.id)
	t:eq(result.user.password, nil)
	t:eq(result.user.email, nil)
	t:assert(f.remote():loginByToken(result.token))
	t:assert(not f.remote():loginByToken(result.token:sub(2)))
	local stale = assert(f.repo:getSession(session.id))
	stale.updated_at = stale.updated_at - 1
	t:assert(not f.remote():loginByToken(f.sessions:encode(stale)))
	stale.updated_at, stale.user_id = session.updated_at, user.id + 1
	t:assert(not f.remote():loginByToken(f.sessions:encode(stale)))
	t:assert(f.users:checkSession(session))
	f.db:close()
end

---@param t testing.T
function test.reset_request(t)
	local f = fixture()
	local user = f.account("recovery")
	local path = "/reset_password/send_code"
	local fields = {email = "Recovery@example.invalid"}
	local invalid, body = f.request(path, "POST", nil, {email = "invalid"})
	t:eq(invalid.headers:get("Location"), nil)
	t:assert(body:find("valid email", 1, true))
	local unknown = f.request(path, "POST", nil, {email = "unknown@example.invalid"})
	check_redirect(t, unknown, "/reset_password?requested=1")
	t:eq(#f.sender.emails, 0)
	local res = f.request(path, "POST", nil, fields)
	check_redirect(t, res, "/reset_password?requested=1")
	check_redirect(t, f.request(path, "POST", nil, fields), "/reset_password?requested=1")
	t:eq(#f.sender.emails, 1)
	local code = assert(f.sender.emails[1]:match("^recovery@example%.invalid: Password reset code: (%x+)$"))
	t:ne(assert(f.repo:getRecentPasswordReset("127.0.0.1", user.id)).code, code)
	local reset = {code = code, password = "new-password", confirm_password = "different"}
	res, body = f.request("/reset_password", "POST", nil, reset)
	t:assert(not body:find(code, 1, true))
	t:assert(not body:find('value="new-password"', 1, true))
	reset.confirm_password = reset.password
	check_redirect(t, f.request("/reset_password", "POST", nil, reset), "/login?password_changed=1")
	t:eq(f.request("/reset_password", "POST", nil, reset).headers:get("Location"), nil)
	t:assert(f.hasher:verify(reset.password, assert(f.repo:getUserInsecure(user.id)).password))
	f.db:close()
end

---@param t testing.T
function test.recovery_unavailable_or_blocked(t)
	local f = fixture()
	local user = f.account("recover")
	local path = "/reset_password/send_code"
	local fields = {email = "recover@example.invalid"}
	f.auth.is_login_captcha_enabled = true
	f.auth.recaptcha.verify = function(_, _, _, action)
		t:eq(action, "reset_password_send_code")
		return nil, "private provider error"
	end
	local res, body = f.request(path, "POST", nil, fields)
	t:eq(res.headers:get("Location"), nil)
	t:assert(body:find("Verification failed", 1, true))
	t:assert(not body:find("private provider error", 1, true))
	t:eq(#f.sender.emails, 0)
	f.auth.is_login_captcha_enabled = false
	f.sender.send = function() error("mail offline") end
	check_redirect(t, f.request(path, "POST", nil, fields), "/reset_password?requested=1")
	t:eq(f.repo:getRecentPasswordReset("127.0.0.1", user.id), nil)
	f.users.email_sender = nil
	t:eq(f.request(path, "POST", nil, fields).status, 503)
	local _, login = f.request("/login", "GET")
	t:assert(not login:find(path, 1, true))
	f.db:close()
end

---@param t testing.T
function test.credential_form_permissions(t)
	local f = fixture()
	local user, cookie = f.account("self")
	local _, other = f.account("other")
	local _, form = f.request("/users/update_password", "GET", other)
	local fields = {current_password = "fixture-old-password", new_password = "new-password",
		confirm_new_password = "new-password", new_email = "OTHER@example.invalid"}
	for _, path in ipairs({"/users/update_password", "/users/update_email"}) do
		t:eq(f.request(path, "GET").status, 404)
		t:eq(f.request(path, "POST", nil, fields).status, 404)
		fields.csrf_token = nil
		t:eq(f.request(path, "POST", cookie, fields).status, 403)
		fields.csrf_token = assert(form:match('name="csrf_token" value="([^"]+)"'))
		t:eq(f.request(path, "POST", cookie, fields).status, 403)
	end
	local _, own = f.request("/users/update_email", "GET", cookie)
	fields.csrf_token = assert(own:match('name="csrf_token" value="([^"]+)"'))
	local _, body = f.request("/users/update_email", "POST", cookie, fields)
	t:assert(body:find("already in use", 1, true))
	t:eq(assert(f.repo:getUserInsecure(user.id)).email, "self@example.invalid")
	f.db:close()
end

---@param t testing.T
function test.native_profile_settings_save(t)
	local f = fixture()
	local user, cookie = f.account("fixture-player")
	local path = "/users/" .. user.id .. "/settings"
	local res, body = f.request(path, "GET", cookie)
	t:eq(res.status, 200)
	t:assert(body:find('action="' .. path .. '" method="post"', 1, true))
	t:assert(body:find("Save preferences", 1, true))

	-- This is an ordinary browser form submission, without HX-Request.
	res = f.request(path, "POST", cookie, settings_form("fixture-renamed"))
	check_redirect(t, res, path)
	local saved = assert(f.repo:getUser(user.id))
	t:eq(saved.name, "fixture-renamed")
	t:eq(saved.discord, "fixture-contact")
	t:eq(saved.country_code, "us")
	t:eq(saved.avatar, "https://example.invalid/avatar.png")
	t:eq(saved.banner, "https://example.invalid/banner.png")
	t:eq(saved.enable_gradient, false) -- supporter-only permission remains intact
	t:eq(saved.color_left, 0x123456)
	t:eq(saved.color_right, 0xabcdef)

	-- Follow exactly the navigation a browser performs after a 303.
	local redirected, page = f.request(res.headers:get("Location") or path, "GET", cookie)
	t:eq(redirected.status, 200)
	t:assert(page:find('value="fixture-renamed"', 1, true))
	t:assert(page:find('value="fixture-contact"', 1, true))
	t:assert(page:find("Save preferences", 1, true))
	f.db:close()
end

---@param t testing.T
function test.profile_settings_validation_and_permissions(t)
	local f = fixture()
	local target, cookie = f.account("fixture-target")
	local _, other_cookie = f.account("fixture-other")
	local path = "/users/" .. target.id .. "/settings"

	for _, invalid_cookie in ipairs({"", other_cookie}) do
		local res = f.request(path, "POST", invalid_cookie, settings_form("unauthorized-name"))
		t:eq(res.status, 400)
		t:eq(res.headers:get("Location"), nil)
	end
	local invalid = settings_form("")
	local res = f.request(path, "POST", cookie, invalid)
	t:eq(res.status, 400)
	t:eq(res.headers:get("Location"), nil)
	t:eq(assert(f.repo:getUser(target.id)).name, "fixture-target")
	f.db:close()
end

---@param t testing.T
function test.native_credential_forms_redirect(t)
	local f = fixture()
	local user, cookie, web_session = f.account("fixture-credentials")
	local other, _, other_session = f.account("fixture-other-account")
	local other_code = f.code(other.id)
	local previous_email_code = f.code(user.id)
	local game = f.remote()
	local game_login = assert(game:login("fixture-credentials@example.invalid", "fixture-old-password"))
	local bancho_player = Player(user.id, user.name, 1)
	local other_player = Player(other.id, other.name, 1)
	f.bancho.players:add(bancho_player)
	f.bancho.players:add(other_player)
	local settings = "/users/" .. user.id .. "/settings"

	local _, form = f.request("/users/update_email", "GET", cookie)
	local csrf = assert(form:match('name="csrf_token" value="([^"]+)"'))
	local res, body = f.request("/users/update_email", "POST", cookie, {
		csrf_token = csrf,
		current_password = "wrong-password",
		new_email = "changed@example.invalid",
	})
	t:eq(res.status, 200)
	t:eq(res.headers:get("Location"), nil)
	t:assert(body:find("invalid credentials", 1, true))
	t:eq(assert(f.repo:getUserInsecure(user.id)).email, "fixture-credentials@example.invalid")

	res = f.request("/users/update_email", "POST", cookie, {
		csrf_token = csrf,
		current_password = "fixture-old-password",
		new_email = "changed@example.invalid",
	})
	check_redirect(t, res, settings)
	t:eq(assert(f.repo:getUserInsecure(user.id)).email, "changed@example.invalid")
	t:assert(assert(f.repo:getAuthCode(previous_email_code.code)).used)
	local pending_code = f.code(user.id)
	local pending_code2 = f.code(user.id)
	local email_page, email_body = f.request(res.headers:get("Location") or settings, "GET", cookie)
	t:eq(email_page.status, 200)
	t:assert(email_body:find("Save preferences", 1, true))

	res, body = f.request("/users/update_password", "POST", cookie, {
		csrf_token = csrf,
		current_password = "fixture-old-password",
		new_password = "fixture-new-password",
		confirm_new_password = "mismatch",
	})
	t:eq(res.status, 200)
	t:eq(res.headers:get("Location"), nil)
	t:assert(body:find("Passwords do not match.", 1, true))
	t:assert(f.hasher:verify("fixture-old-password", assert(f.repo:getUserInsecure(user.id)).password))
	t:assert(game:checkSession())
	t:assert(not assert(f.repo:getAuthCode(pending_code.code)).used)

	res = f.request("/users/update_password", "POST", cookie, {
		csrf_token = csrf,
		current_password = "fixture-old-password",
		new_password = "fixture-new-password",
		confirm_new_password = "fixture-new-password",
	})
	check_redirect(t, res, "/login?password_changed=1")
	t:assert(assert(res.headers:get("Set-Cookie")):find("Max-Age=0", 1, true))
	t:assert(f.hasher:verify("fixture-new-password", assert(f.repo:getUserInsecure(user.id)).password))
	-- Even a copy of the old website/game credentials must no longer work.
	t:eq(f.users:checkSession(web_session), nil)
	t:eq(game:checkSession(), nil)
	t:eq(game:updateSession(), nil)
	local reconnect = f.remote()
	t:assert(not reconnect:loginByToken(game_login.token))
	t:eq(reconnect.user.id, nil)
	t:assert(not reconnect:login("changed@example.invalid", "fixture-old-password"))
	local new_login = assert(reconnect:login("changed@example.invalid", "fixture-new-password"))
	t:assert(f.remote():loginByToken(new_login.token))
	t:eq(f.request(settings, "GET", cookie).status, 404)
	t:assert(f.users:checkSession(other_session))
	t:assert(assert(f.repo:getAuthCode(pending_code.code)).used)
	t:assert(assert(f.repo:getAuthCode(pending_code2.code)).used)
	t:assert(not assert(f.repo:getAuthCode(other_code.code)).used)
	t:eq(f.bancho.players:get(bancho_player.token), nil)
	t:eq(f.bancho.players:get(other_player.token), other_player)
	local bancho_repo = SeaUserRepo(f.repo)
	t:eq(bancho_repo:findUserByNameAndPassword(user.name, digest.hash("md5", "fixture-old-password", true)), nil)
	t:assert(bancho_repo:findUserByNameAndPassword(user.name, digest.hash("md5", "fixture-new-password", true)))
	local password_page, password_body = f.request(assert(res.headers:get("Location")), "GET", cookie)
	t:eq(password_page.status, 200)
	t:assert(password_body:find("Password changed. Sign in with your new password.", 1, true))
	t:assert(password_body:find('action="/login" method="post"', 1, true))
	f.db:close()
end

---@param t testing.T
function test.htmx_profile_settings_redirect_preserved(t)
	local f = fixture()
	local user, cookie = f.account("fixture-htmx")
	local path = "/users/" .. user.id .. "/settings"
	local res = f.request(path, "POST", cookie, settings_form("fixture-hx-renamed"), true)
	t:eq(res.status, 200)
	t:eq(res.headers:get("HX-Location"), path)
	t:eq(res.headers:get("Location"), nil)
	t:eq(assert(f.repo:getUser(user.id)).name, "fixture-hx-renamed")
	f.db:close()
end

---@param t testing.T
function test.password_recovery_revokes_all_prior_credentials(t)
	local f = fixture()
	local user, cookie, web_session = f.account("fixture-recovery")
	local game = f.remote()
	local game_login = assert(game:login("fixture-recovery@example.invalid", "fixture-old-password"))
	local other, other_cookie, other_session = f.account("fixture-recovery-other")
	local reset = f.code(user.id)
	local spare = f.code(user.id)
	local other_code = f.code(other.id)
	local bancho_player = Player(user.id, user.name, 1)
	f.bancho.players:add(bancho_player)

	local res = f.request("/reset_password", "POST", nil, {
		code = reset.code, password = "fixture-new-password", confirm_password = "wrong-confirmation",
	})
	t:eq(res.status, 200)
	t:assert(f.users:checkSession(web_session))
	t:assert(game:checkSession())
	t:assert(not assert(f.repo:getAuthCode(reset.code)).used)

	-- Recover the target account while another account is signed in: revoke
	-- only the target's tokens, and preserve the unrelated browser cookie.
	res = f.request("/reset_password", "POST", other_cookie, {
		code = reset.code, password = "fixture-new-password", confirm_password = "fixture-new-password",
	})
	check_redirect(t, res, "/login?password_changed=1")
	t:eq(res.headers:get("Set-Cookie"), nil)
	t:eq(f.users:checkSession(web_session), nil)
	t:eq(game:checkSession(), nil)
	t:eq(game:updateSession(), nil)
	t:assert(not f.remote():loginByToken(game_login.token))
	t:assert(not f.remote():login("fixture-recovery@example.invalid", "fixture-old-password"))
	local new_login = assert(f.remote():login("fixture-recovery@example.invalid", "fixture-new-password"))
	t:assert(f.remote():loginByToken(new_login.token))
	t:eq(f.request("/users/" .. user.id .. "/settings", "GET", cookie).status, 404)
	t:eq(f.request("/users/" .. other.id .. "/settings", "GET", other_cookie).status, 200)
	t:assert(f.users:checkSession(other_session))
	t:assert(assert(f.repo:getAuthCode(reset.code)).used)
	t:assert(assert(f.repo:getAuthCode(spare.code)).used)
	t:assert(not assert(f.repo:getAuthCode(other_code.code)).used)
	t:eq(f.bancho.players:get(bancho_player.token), nil)
	local bancho_repo = SeaUserRepo(f.repo)
	t:eq(bancho_repo:findUserByNameAndPassword(user.name, digest.hash("md5", "fixture-old-password", true)), nil)
	t:assert(bancho_repo:findUserByNameAndPassword(user.name, digest.hash("md5", "fixture-new-password", true)))
	f.db:close()
end

---@param t testing.T
function test.password_changes_rollback_revocation_on_failure(t)
	local f = fixture()
	local user, _, session = f.account("fixture-rollback")
	local code = f.code(user.id)
	local old_password = assert(f.repo:getUserInsecure(user.id)).password
	local old_bancho = assert(f.repo:getBanchoCredential(user.id)).password_md5_bcrypt
	local revoke = f.repo.revokePasswordResetCodes
	f.repo.revokePasswordResetCodes = function(self, id)
		revoke(self, id)
		error("fixture failure after password/session/code writes")
	end
	t:assert(not pcall(f.users.updatePassword, f.users, user, "fixture-old-password", "fixture-new-password", os.time()))
	t:eq(assert(f.repo:getUserInsecure(user.id)).password, old_password)
	t:eq(assert(f.repo:getBanchoCredential(user.id)).password_md5_bcrypt, old_bancho)
	t:assert(f.users:checkSession(session))
	t:assert(not assert(f.repo:getAuthCode(code.code)).used)
	t:assert(not pcall(f.users.updatePasswordUsingCode, f.users, os.time(), code.code, "fixture-new-password"))
	t:eq(assert(f.repo:getUserInsecure(user.id)).password, old_password)
	t:eq(assert(f.repo:getBanchoCredential(user.id)).password_md5_bcrypt, old_bancho)
	t:assert(f.users:checkSession(session))
	t:assert(not assert(f.repo:getAuthCode(code.code)).used)
	f.db:close()
end

return test
