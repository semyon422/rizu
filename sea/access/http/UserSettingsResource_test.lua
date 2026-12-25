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

local test = {}

local function fixture()
	local db = ServerSqliteDatabase(LjsqliteDatabase())
	db.path = ":memory:"
	db:open()
	local repo = UsersRepo(db.models)
	local hasher = BcryptPasswordHasher()
	local users = Users(repo, hasher, FakeEmailSender())
	local sessions = Sessions("sea", "settings-fixture-secret")
	local time = os.time()
	local views = Views(etlua.autoload(), "sea/shared/http/layout.etlua")
	local router = Router()
	-- Only these account/settings routes are exercised; the leaderboard,
	-- dan, activity and online dependencies are not used by them.
	local resource = UserResource(users, UserRoles(repo), UserBadges(repo),
		nil --[[@as sea.Leaderboards]], nil --[[@as sea.Dans]],
		nil --[[@as sea.UserActivityGraph]], views, nil --[[@as sea.UserConnections]])
	router:route({resource})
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
	---@return sea.User, string
	local function account(name)
		local values = UserInsecure()
		values.name, values.email, values.password = name, name .. "@example.invalid", "fixture-old-password"
		values.created_at, values.latest_activity = time, time
		local registered = assert(users:register(User(), "fixture-" .. name, time, values))
		return registered.user, "sea=" .. sessions:encode(registered.session)
	end

	---@param path string
	---@param method web.HttpMethod
	---@param cookie string?
	---@param fields table?
	---@param hx_request boolean?
	---@return web.Response, string
	local function request(path, method, cookie, fields, hx_request)
		local content = fields and http_util.encode_query_string(fields) or ""
		local headers = ("Host: localhost\r\nContent-Type: application/x-www-form-urlencoded\r\nContent-Length: %d\r\n"):format(#content)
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

	return {db = db, repo = repo, hasher = hasher, account = account, request = request}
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
	local user, cookie = f.account("fixture-credentials")
	local settings = "/users/" .. user.id .. "/settings"

	local res, body = f.request("/users/update_email", "POST", cookie, {
		current_password = "wrong-password",
		new_email = "changed@example.invalid",
	})
	t:eq(res.status, 200)
	t:eq(res.headers:get("Location"), nil)
	t:assert(body:find("invalid credentials", 1, true))
	t:eq(assert(f.repo:getUserInsecure(user.id)).email, "fixture-credentials@example.invalid")

	res = f.request("/users/update_email", "POST", cookie, {
		current_password = "fixture-old-password",
		new_email = "changed@example.invalid",
	})
	check_redirect(t, res, settings)
	t:eq(assert(f.repo:getUserInsecure(user.id)).email, "changed@example.invalid")
	local email_page, email_body = f.request(res.headers:get("Location") or settings, "GET", cookie)
	t:eq(email_page.status, 200)
	t:assert(email_body:find("Save preferences", 1, true))

	res, body = f.request("/users/update_password", "POST", cookie, {
		current_password = "fixture-old-password",
		new_password = "fixture-new-password",
		confirm_new_password = "mismatch",
	})
	t:eq(res.status, 200)
	t:eq(res.headers:get("Location"), nil)
	t:assert(body:find("not matching new_password", 1, true))
	t:assert(f.hasher:verify("fixture-old-password", assert(f.repo:getUserInsecure(user.id)).password))

	res = f.request("/users/update_password", "POST", cookie, {
		current_password = "fixture-old-password",
		new_password = "fixture-new-password",
		confirm_new_password = "fixture-new-password",
	})
	check_redirect(t, res, settings)
	t:assert(f.hasher:verify("fixture-new-password", assert(f.repo:getUserInsecure(user.id)).password))
	local password_page, password_body = f.request(res.headers:get("Location") or settings, "GET", cookie)
	t:eq(password_page.status, 200)
	t:assert(password_body:find("Save preferences", 1, true))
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

return test
