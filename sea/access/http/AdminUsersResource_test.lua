---@type {verify: fun(password: string, hash: string): boolean}
local bcrypt = require("bcrypt")
local digest = require("digest")
local App = require("sea.app.App")
local AdminUsersResource = require("sea.access.http.AdminUsersResource")
local Users = require("sea.access.Users")
local User = require("sea.access.User")
local UserInsecure = require("sea.access.UserInsecure")
local UserRole = require("sea.access.UserRole")
local AuthCode = require("sea.access.AuthCode")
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
local BanchoServer = require("bancho.server.BanchoServer")
local BanchoConfig = require("bancho.config.BanchoConfig")
local Player = require("bancho.model.Player")
local UserSettingsPage = require("sea.access.http.UserSettingsPage")
---@type {b64: fun(value: string): string}
local mime = require("mime")
local json = require("web.json")
local http_util = require("web.http.util")

local test = {}

local function fixture()
	local db = ServerSqliteDatabase(LjsqliteDatabase())
	db.path = ":memory:"
	db:open()
	local repo = UsersRepo(db.models)
	local users = Users(repo, BcryptPasswordHasher(), FakeEmailSender())
	local sessions = Sessions("sea", "fake-test-session-secret")
	local time = os.time()
	local views = Views(etlua.autoload(), "sea/shared/http/layout.etlua")
	local router = Router()
	local bancho = BanchoServer(BanchoConfig())
	router:route({AdminUsersResource(users, views, sessions, bancho)})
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
	---@param role sea.Role?
	---@param expired boolean?
	---@return sea.User, sea.Session, string, string
	local function account(name, role, expired)
		local values = UserInsecure()
		values.name, values.email, values.password = name, name .. "@example.invalid", "fixture-" .. name .. "-old-password"
		values.created_at, values.latest_activity = time, time
		local registered = assert(users:register(User(), "fixture-" .. name, time, values))
		local user = registered.user
		if role then
			local user_role = UserRole(role, time - 10)
			user_role.user_id = user.id
			if expired then user_role.expires_at = time - 1 end
			repo:createUserRole(user_role)
		end
		local session = registered.session
		local cookie = sessions:encode(session)
		local csrf = assert(sessions:decode(cookie)).csrf_token --[[@as string]]
		return users:getUser(user.id), session, "sea=" .. cookie, csrf
	end

	---@param path string
	---@param method web.HttpMethod
	---@param cookie string?
	---@param fields table?
	---@return web.Response, string
	local function request(path, method, cookie, fields)
		local content = fields and http_util.encode_query_string(fields) or ""
		local headers = ("Host: localhost\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: %d\r\n"):format(#content)
		if cookie then headers = headers .. "Cookie: " .. cookie .. "\r\n" end
		local socket = StringSocket(method .. " " .. path .. " HTTP/1.1\r\n" .. headers .. "\r\n" .. content)
		local req = Request(ExtendedSocket(socket))
		assert(req:receive_headers())
		local output = StringSocket()
		local res = Response(ExtendedSocket(output))
		App.handleRequest(app, req, res, "127.0.0.1", 80)
		return res, output.remainder
	end

	return {db = db, repo = repo, users = users, sessions = sessions, time = time, account = account, request = request, bancho = bancho}
end

---@param token string
---@param actor string?
---@return {[string]: string?}
local function form(token, actor)
	return {
		csrf_token = token,
		admin_password = "fixture-" .. (actor or "admin") .. "-old-password",
		new_password = "fixture-new-password",
		confirm_new_password = "fixture-new-password",
		confirm_target = "yes",
	}
end

---@param t testing.T
function test.admin_reset_web_flow(t)
	local f = fixture()
	local _, admin_session, admin_cookie, csrf = f.account("admin", "admin")
	local target, old_session, target_cookie = f.account("player")
	local other, other_session = f.account("other")
	local path = "/admin/users/" .. target.id
	local bancho_player = Player(target.id, target.name, 1)
	local other_player = Player(other.id, other.name, 1)
	f.bancho.players:add(bancho_player)
	f.bancho.players:add(other_player)
	local res, body = f.request("/admin/users?search=player", "GET", admin_cookie)
	t:eq(res.status, 200)
	t:eq(res.headers:get("Cache-Control"), "no-store")
	t:assert(body:find("User management", 1, true))
	t:assert(body:find(path, 1, true))
	t:assert(not body:find("other@example.invalid", 1, true))
	res, body = f.request("/admin/users?search=%23" .. target.id, "GET", admin_cookie)
	t:eq(res.status, 200)
	t:assert(body:find(path, 1, true))

	res, body = f.request(path, "GET", admin_cookie)
	t:eq(res.status, 200)
	t:assert(body:find("Your administrator password", 1, true))
	t:assert(body:find('name="csrf_token" value="' .. csrf .. '"', 1, true))
	t:assert(not body:find("fixture-admin-old-password", 1, true) and not body:find("fixture-player-old-password", 1, true))

	-- Profile fields must survive a credential-only change.
	local update = assert(f.repo:getUser(target.id))
	update.description, update.discord, update.avatar = "fixture bio", "fixture-discord", "fixture-avatar"
	f.repo:updateUser(update)
	local code = AuthCode()
	code.user_id, code.type, code.ip = target.id, "password_reset", "fixture-ip"
	code.created_at, code.expires_at = f.time, f.time + 1000
	code = f.repo:createAuthCode(code)

	local login = UserInsecure()
	login.email, login.password = "player@example.invalid", "fixture-player-old-password"
	local extra = assert(f.users:login(User(), "fixture-second-session", f.time, login))
	res, body = f.request(path, "POST", admin_cookie, form(csrf))
	t:eq(res.status, 303)
	t:eq(res.headers:get("Location"), path .. "?password_reset=1")
	t:assert(not body:find("fixture-new-password", 1, true))
	t:assert(not body:find("fixture-admin-old-password", 1, true) and not body:find("fixture-player-old-password", 1, true))
	local updated = assert(f.repo:getUserInsecure(target.id))
	t:assert(updated.password ~= "fixture-new-password")
	t:assert(bcrypt.verify("fixture-new-password", updated.password))
	t:assert(not bcrypt.verify("fixture-player-old-password", updated.password))
	t:eq(updated.description, "fixture bio")
	t:eq(updated.discord, "fixture-discord")
	t:eq(updated.avatar, "fixture-avatar")
	t:eq(updated.email, "player@example.invalid")
	local bancho = assert(f.repo:getBanchoCredential(target.id))
	t:assert(bcrypt.verify(digest.hash("md5", "fixture-new-password", true), bancho.password_md5_bcrypt))
	t:assert(not bcrypt.verify(digest.hash("md5", "fixture-player-old-password", true), bancho.password_md5_bcrypt))
	t:eq(f.users:checkSession(old_session), nil)
	t:eq(f.users:checkSession(extra.session), nil)
	t:eq(f.bancho.players:get(bancho_player.token), nil)
	t:eq(f.bancho.players:get(other_player.token), other_player)
	t:eq(f.users:updateSession(target, old_session), nil)
	t:eq(f.users:checkSession(old_session), nil)
	t:assert(f.users:checkSession(admin_session))
	t:assert(f.users:checkSession(other_session))
	t:eq(f.users:checkSession(assert(f.repo:getSession(old_session.id))), nil)
	t:assert(assert(f.repo:getAuthCode(code.code)).used)

	local failed, err = f.users:login(User(), "fixture-login-after-reset", f.time, login)
	t:eq(failed, nil)
	t:eq(err, "invalid_credentials")
	login.password = "fixture-new-password"
	t:assert(f.users:login(User(), "fixture-login-after-reset", f.time, login))
	local denied = f.request(path, "GET", target_cookie)
	t:eq(denied.status, 404)
	res, body = f.request(path .. "?password_reset=1", "GET", admin_cookie)
	t:eq(res.status, 200)
	t:assert(body:find("Password reset completed", 1, true))
	t:assert(not body:find("fixture-new-password", 1, true))
	f.db:close()
end

---@param t testing.T
function test.admin_reset_denials(t)
	local f = fixture()
	local admin, _, admin_cookie, csrf = f.account("admin", "admin")
	local target = f.account("player")
	local _, _, player_cookie, player_csrf = f.account("other")
	local _, _, moderator_cookie, moderator_csrf = f.account("mod", "moderator")
	local peer = f.account("peer", "admin")
	local owner, _, owner_cookie, owner_csrf = f.account("owner", "owner")
	local _, expired_session, expired_cookie, expired_csrf = f.account("expired", "admin", true)
	local banned, _, banned_cookie, banned_csrf = f.account("banned", "admin")
	banned.is_banned = true
	f.repo:updateUser(banned)
	local path = "/admin/users/" .. target.id
	local before = assert(f.repo:getUserInsecure(target.id)).password

	for _, actor in ipairs({
		{player_cookie, player_csrf}, {moderator_cookie, moderator_csrf},
		{expired_cookie, expired_csrf}, {banned_cookie, banned_csrf},
	}) do
		t:eq(f.request("/admin/users", "GET", actor[1]).status, 404)
		t:eq(f.request(path, "GET", actor[1]).status, 404)
		t:eq(f.request(path, "POST", actor[1], form(actor[2])).status, 404)
	end
	t:eq(f.request(path, "POST", nil, form(csrf)).status, 404)
	for _, id in ipairs({admin.id, peer.id, owner.id}) do
		local res, body = f.request("/admin/users/" .. id, "GET", admin_cookie)
		t:eq(res.status, 200)
		t:assert(not body:find('name="new_password"', 1, true))
		t:eq(f.request("/admin/users/" .. id, "POST", admin_cookie, form(csrf)).status, 403)
	end
	for _, id in ipairs({"0", "bogus", "99999"}) do
		t:eq(f.request("/admin/users/" .. id, "GET", admin_cookie).status, 404)
		t:eq(f.request("/admin/users/" .. id, "POST", admin_cookie, form(csrf)).status, 404)
	end
	---@type (fun(v: {[string]: string?}))[]
	local csrf_changes = {
		function(v) v.csrf_token = nil end,
		function(v) v.csrf_token = "wrong" end,
	}
	for _, action in ipairs(csrf_changes) do
		local fields = form(csrf)
		action(fields)
		t:eq(f.request(path, "POST", admin_cookie, fields).status, 403)
	end
	-- A token from another authenticated session cannot substitute for this cookie.
	t:eq(f.request(path, "POST", admin_cookie, form(owner_csrf, "owner")).status, 403)
	---@type (fun(v: {[string]: string?}))[]
	local invalid_forms = {
		function(v) v.new_password = "short" end,
		function(v) v.new_password = ("é"):rep(37) end,
		function(v) v.new_password = "aaaa\0bbbb" end,
		function(v) v.confirm_new_password = "does-not-match" end,
		function(v) v.confirm_target = nil end,
		function(v) v.admin_password = "wrong-admin-password" end,
		function(v) v.admin_password = "fixture-player-old-password" end,
	}
	for _, action in ipairs(invalid_forms) do
		local fields = form(csrf)
		action(fields)
		local res, body = f.request(path, "POST", admin_cookie, fields)
		t:eq(res.status, 200)
		t:assert(body:find('role="alert"', 1, true))
		t:assert(not body:find("fixture-new-password", 1, true))
		t:assert(not body:find("wrong-admin-password", 1, true))
		t:assert(not body:find("fixture-player-old-password", 1, true))
	end
	t:eq(assert(f.repo:getUserInsecure(target.id)).password, before)
	local res = f.request("/admin/users/" .. peer.id, "POST", owner_cookie, form(owner_csrf, "owner"))
	t:eq(res.status, 303)
	-- A cached copy of an admin whose role expired cannot bypass the domain policy.
	local _, err = f.users:adminResetPassword(expired_session, f.time, target.id, "fixture-expired-old-password", "fixture-new-password")
	t:eq(err, "not allowed")
	t:eq(assert(f.repo:getUserInsecure(target.id)).password, before)
	local stale_admin, stale_session = f.account("stale-admin", "admin")
	local role = assert(f.repo:getUserRole(stale_admin.id, "admin"))
	f.repo:deleteUserRole(role)
	local _, stale_err = f.users:adminResetPassword(stale_session, f.time, target.id, "fixture-stale-admin-old-password", "fixture-new-password")
	t:eq(stale_err, "not allowed")
	f.db:close()
end

---@param t testing.T
function test.revocation_during_hashing(t)
	local f = fixture()
	local admin, session = f.account("admin", "admin")
	local target = f.account("player")
	local before = assert(f.repo:getUserInsecure(target.id)).password
	local digest_password = f.users.password_hasher.digest
	local function revoke()
		assert(f.users:logout(admin, session.id))
	end
	f.users.password_hasher.digest = function(self, password)
		revoke()
		return digest_password(self, password)
	end
	local _, err = f.users:adminResetPassword(session, f.time, target.id, "fixture-admin-old-password", "fixture-new-password")
	t:eq(err, "not allowed")

	local code = assert(f.users:createAndSendPasswordResetAuthCode("fixture", "player@example.invalid", f.time, 60, 0))
	revoke = function() f.repo:revokePasswordResetCodes(target.id) end
	local _, code_err = f.users:updatePasswordUsingCode(f.time, code, "fixture-new-password")
	t:eq(code_err, "code used")
	t:eq(assert(f.repo:getUserInsecure(target.id)).password, before)
	f.db:close()
end

---@param t testing.T
function test.admin_reset_rolls_back(t)
	local f = fixture()
	local _, admin_session = f.account("admin", "admin")
	local target, session = f.account("player")
	local old = assert(f.repo:getUserInsecure(target.id)).password
	local old_bancho = assert(f.repo:getBanchoCredential(target.id)).password_md5_bcrypt
	local sync = f.users.bancho_credentials.saveHash
	f.users.bancho_credentials.saveHash = function(self, id, password, time)
		sync(self, id, password, time)
		error("fixture failure after credential write")
	end
	t:assert(not pcall(f.users.adminResetPassword, f.users, admin_session, f.time, target.id, "fixture-admin-old-password", "fixture-new-password"))
	t:eq(assert(f.repo:getUserInsecure(target.id)).password, old)
	t:eq(assert(f.repo:getBanchoCredential(target.id)).password_md5_bcrypt, old_bancho)
	t:assert(f.users:checkSession(session))
	f.db:close()
end

---@param t testing.T
function test.admin_reset_rejects_concurrent_old_login(t)
	local f = fixture()
	local _, admin_session = f.account("admin", "admin")
	local target, old_session = f.account("player")
	local verify = f.users.password_hasher.verify
	local raced = false
	f.users.password_hasher.verify = function(self, password, hash)
		local valid = verify(self, password, hash)
		if valid and password == "fixture-player-old-password" and not raced then
			raced = true
			assert(f.users:adminResetPassword(admin_session, f.time, target.id, "fixture-admin-old-password", "fixture-new-password"))
		end
		return valid
	end
	local values = UserInsecure()
	values.email, values.password = "player@example.invalid", "fixture-player-old-password"
	local result, err = f.users:login(User(), "fixture-concurrent-login", f.time, values)
	t:assert(raced)
	t:eq(result, nil)
	t:eq(err, "invalid_credentials")
	t:eq(f.users:checkSession(old_session), nil)
	t:assert(bcrypt.verify(digest.hash("md5", "fixture-new-password", true),
		assert(f.repo:getBanchoCredential(target.id)).password_md5_bcrypt))
	local code = AuthCode()
	code.user_id, code.type, code.ip = target.id, "login_link", "fixture-code"
	code.created_at, code.expires_at = f.time, f.time + 10
	code = f.repo:createAuthCode(code)
	local _, code_err = f.users:updatePasswordUsingCode(f.time, code.code, "should-not-work")
	t:eq(code_err, "code not found")
	f.db:close()
end

---@param t testing.T
function test.admin_reset_legacy_signed_session_and_settings_links(t)
	local f = fixture()
	local admin, session, _, _ = f.account("admin", "admin")
	local target = f.account("player")
	local path = "/admin/users/" .. target.id
	-- Simulate a valid older cookie without a CSRF field.
	local unsigned = {
		id = session.id, user_id = session.user_id, active = true,
		created_at = session.created_at, updated_at = session.updated_at,
	}
	local message = mime.b64(json.encode(unsigned))
	local legacy = "sea=" .. message .. "." .. mime.b64(f.sessions:hmac(message))
	t:eq(f.request(path, "POST", legacy, form("")).status, 403)
	local res, body = f.request(path, "GET", legacy)
	t:eq(res.status, 200)
	local set_cookie = assert(res.headers:get("Set-Cookie"))
	local cookie = assert(set_cookie:match("^(sea=[^;]+)"))
	local token = assert(body:match('name="csrf_token" value="([^"]+)"'))
	t:assert(#token > 0)
	t:eq(f.request(path, "POST", cookie .. "tampered", form(token)).status, 404)
	-- The target's own settings still have self-service controls. The admin
	-- sees the target-specific reset link rather than misleading self links.
	local views = Views(etlua.autoload())
	local function settings(actor)
		return views:render("sea/access/http/user_settings.etlua", {
			user = target, session_user = actor, page = UserSettingsPage(actor, target),
		})
	end
	local self_settings = settings(target)
	t:assert(self_settings:find('href="/users/update_password"', 1, true))
	t:assert(not self_settings:find(path, 1, true))
	local admin_settings = settings(admin)
	t:assert(admin_settings:find(path, 1, true))
	t:assert(not admin_settings:find('href="/users/update_password"', 1, true))
	t:eq(f.request(path, "POST", cookie, form(token)).status, 303)
	f.db:close()
end

return test
