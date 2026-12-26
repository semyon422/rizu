local types = require("sea.shared.types")
local http_util = require("web.http.util")
local JsonResponse = require("sea.shared.http.JsonResponse")
local IResource = require("web.framework.IResource")
local UserInsecure = require("sea.access.UserInsecure")
local password_changed = require("sea.access.http.password_changed")

---@class sea.AuthResource: web.IResource
---@operator call: sea.AuthResource
local AuthResource = IResource + {}

AuthResource.routes = {
	{"/login", {GET = "login", POST = "login"}},
	{"/api/v2/auth/login", {POST = "loginJson"}},
	{"/logout", {POST = "logout"}},
	{"/register", {GET = "register", POST = "register"}},
	{"/reset_password/send_code", {GET = "resetPasswordSendCode", POST = "resetPasswordSendCode"}},
	{"/reset_password", {GET = "resetPassword", POST = "resetPassword"}},
}

---@param sessions web.Sessions
---@param users sea.Users
---@param views web.Views
---@param bancho bancho.server.BanchoServer
function AuthResource:new(sessions, users, views, bancho)
	self.sessions = sessions
	self.users = users
	self.views = views
	self.bancho = bancho
end

---@param recaptcha web.Recaptcha
---@param login_enabled boolean
---@param register_enabled boolean
function AuthResource:setRecaptcha(recaptcha, login_enabled, register_enabled)
	self.recaptcha = recaptcha
	self.is_login_captcha_enabled = login_enabled
	self.is_register_captcha_enabled = register_enabled
end

local messages = {
	disabled = "This feature is currently disabled.",
	invalid_credentials = "Incorrect email or password.",
	rate_exceeded = "Please wait before registering another account.",
	email_taken = "This email address is already in use.",
	name_taken = "This nickname is already in use.",
	["invalid new password"] = "Use 8–64 characters.",
}

---@private
---@param res web.IResponse
---@param ctx sea.RequestContext
---@param page string
---@param err string?
function AuthResource:render(res, ctx, page, err)
	ctx.errors = err and {messages[err] or err}
	ctx.main_container_type = "none"
	ctx.can_send_code = self.users.email_sender ~= nil
	self.views:render_send(res, "sea/access/http/" .. page .. ".etlua", ctx, true)
end

---@private
---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
---@param action string
---@return {[string]: string}?
function AuthResource:form(req, res, ctx, action)
	res.headers:set("Cache-Control", "no-store")
	ctx.recaptcha_site_key = self.recaptcha.site_key
	ctx.is_captcha_enabled = self.is_login_captcha_enabled
	if action == "register" then
		ctx.is_captcha_enabled = self.is_register_captcha_enabled
	end
	if req.method == "GET" then
		self:render(res, ctx, action)
		return
	end
	local fields = http_util.get_form(req)
	if not fields then
		res.status = 400
		return
	end

	ctx.email = fields.email
	ctx.nickname = fields.name
	if ctx.is_captcha_enabled then
		local ok, verified = pcall(self.recaptcha.verify, self.recaptcha, ctx.ip, fields, action)
		if not ok or not verified then
			self:render(res, ctx, action, "Verification failed. Please try again.")
			return
		end
	end
	return fields
end

---@param fields table
---@return sea.UserInsecure
local function credentials(fields)
	local user = UserInsecure()
	user.name, user.email, user.password = fields.name, fields.email, fields.password
	return user
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:login(req, res, ctx)
	local fields = self:form(req, res, ctx, "login")
	if not fields then return end
	local su, err = self.users:login(ctx.session_user, ctx.ip, ctx.time, credentials(fields))
	if not su then return self:render(res, ctx, "login", err) end

	self.sessions:set(res.headers, su.session)
	res.status = 303
	res.headers:set("Location", "/")
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:loginJson(req, res, ctx)
	res.headers:set("Cache-Control", "no-store")
	local fields = http_util.get_json(req)
	if type(fields) ~= "table" then
		res.status = 400
		return JsonResponse.send(res, {errors = {"invalid request"}})
	end
	local su, err = self.users:login(ctx.session_user, ctx.ip, ctx.time, credentials(fields))
	if not su then
		return JsonResponse.send(res, {errors = {err}})
	end
	JsonResponse.send(res, {
		user = su.user,
		session = su.session,
		token = self.sessions:encode(su.session),
	})
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:logout(req, res, ctx)
	self.users:logout(ctx.session_user, ctx.session and ctx.session.id)
	self.sessions:set(res.headers, {}, 0)
	if req.headers:get("HX-Request") == "true" then
		res.headers:set("HX-Redirect", "/")
	else
		res.status = 303
		res.headers:set("Location", "/")
	end
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:register(req, res, ctx)
	local fields = self:form(req, res, ctx, "register")
	if not fields then return end
	if fields.agree_to_terms_of_use ~= "on" then
		return self:render(res, ctx, "register", "Please agree to the terms of use.")
	end
	if fields.password ~= fields.confirm_password then
		return self:render(res, ctx, "register", "Passwords do not match.")
	end
	local su, err = self.users:register(ctx.session_user, ctx.ip, ctx.time, credentials(fields))
	if not su then return self:render(res, ctx, "register", err) end

	self.sessions:set(res.headers, su.session)
	res.status = 303
	res.headers:set("Location", "/")
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:resetPasswordSendCode(req, res, ctx)
	if not self.users.email_sender then
		res.status = 503
		return self:render(res, ctx, "reset_password_send_code", "Email recovery is unavailable. Contact an administrator.")
	end
	local fields = self:form(req, res, ctx, "reset_password_send_code")
	if not fields then return end

	local email = fields.email
	if not types.email(email) then
		return self:render(res, ctx, "reset_password_send_code", "Enter a valid email address.")
	end

	-- Keep the mail provider's response time out of the account lookup response.
	local function deliver(premature)
		if premature then return end
		local _, err = self.users:createAndSendPasswordResetAuthCode(ctx.ip, email, ctx.time, 30 * 60, 5 * 60)
		if err == "delivery failed" then print("Password reset email delivery failed") end
	end
	if ngx and ngx.timer then
		if not ngx.timer.at(0, deliver) then
			return self:render(res, ctx, "reset_password_send_code", "Email recovery is busy. Please try again.")
		end
	else
		deliver(false)
	end
	res.status = 303
	res.headers:set("Location", "/reset_password?requested=1")
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AuthResource:resetPassword(req, res, ctx)
	local fields = self:form(req, res, ctx, "reset_password")
	if not fields then return end
	if fields.password ~= fields.confirm_password then
		return self:render(res, ctx, "reset_password", "Passwords do not match.")
	end
	local user, err = self.users:updatePasswordUsingCode(ctx.time, fields.code, fields.password)
	if not user then
		return self:render(res, ctx, "reset_password", err == "invalid new password" and err or "Invalid or expired code.")
	end
	password_changed(req, res, ctx, self.sessions, self.bancho, user.id)
end

return AuthResource
