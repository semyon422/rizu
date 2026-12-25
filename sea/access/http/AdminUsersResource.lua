local IResource = require("web.framework.IResource")
local http_util = require("web.http.util")
local positive_integer = require("sea.shared.http.positive_integer")
local types = require("sea.shared.types")

---@class sea.AdminUsersResource: web.IResource
---@operator call: sea.AdminUsersResource
local AdminUsersResource = IResource + {}

AdminUsersResource.routes = {
	{"/admin/users", {GET = "getUsers"}},
	{"/admin/users/:user_id", {GET = "getAccount", POST = "resetPassword"}},
}

---@param users sea.Users
---@param views web.Views
---@param sessions web.Sessions
---@param bancho bancho.server.BanchoServer
function AdminUsersResource:new(users, views, sessions, bancho)
	self.users = users
	self.views = views
	self.sessions = sessions
	self.bancho = bancho
end

---@param res web.IResponse
---@param ctx sea.RequestContext
---@return boolean
function AdminUsersResource:authorize(res, ctx)
	res.headers:set("Cache-Control", "no-store")
	res.headers:set("Referrer-Policy", "same-origin")
	local user = ctx.session_user
	if user:isAnon() or user.is_banned or not user:hasRole("admin", ctx.time) then
		res.status = 404
		self.views:render_send(res, "sea/shared/http/not_found.etlua", ctx, true)
		return false
	end
	return true
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AdminUsersResource:getUsers(req, res, ctx)
	if not self:authorize(res, ctx) then return end
	local search = ctx.query.search or ""
	if search ~= "" and (not types.name(search) or search:find("%z")) then
		res.status = 400
		local message = "Invalid account search"
		res:set_length(#message)
		res:send(message)
		return
	end
	local page = positive_integer(ctx.query.page or "1") or 1
	ctx.search = search
	local id_search = search:match("^#(%d+)$")
	if id_search then
		local target = self.users:getUser(positive_integer(id_search))
		ctx.users = not target:isAnon() and {target} or {}
		ctx.total, ctx.pages, ctx.current_page = #ctx.users, #ctx.users, 1
	else
		ctx.users, ctx.total, ctx.pages, ctx.current_page = self.users:getPublicPage(page, 50, search)
	end
	ctx.meta_tags.title = "User management"
	self.views:render_send(res, "sea/access/http/admin_users.etlua", ctx, true)
end

---@param res web.IResponse
---@param ctx sea.RequestContext
---@return sea.User?
function AdminUsersResource:findTarget(res, ctx)
	local id = positive_integer(ctx.path_params.user_id)
	local target = self.users:getUser(id)
	if target:isAnon() then
		res.status = 404
		self.views:render_send(res, "sea/shared/http/not_found.etlua", ctx, true)
		return
	end
	return target
end

---@param req web.IRequest
---@param ctx sea.RequestContext
---@return table?
function AdminUsersResource:getSignedSession(req, ctx)
	local signed = self.sessions:get(req.headers)
	local session = ctx.session
	if not signed or not session or not session.active
		or signed.id ~= session.id or signed.user_id ~= ctx.session_user.id
		or signed.updated_at ~= session.updated_at then
		return
	end
	return signed
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
---@param target sea.User
---@param message string?
function AdminUsersResource:renderAccount(req, res, ctx, target, message)
	ctx.user = target
	ctx.can_reset_password = self.users.users_access:canResetPassword(ctx.session_user, target, ctx.time)
	ctx.can_update_account = self.users.users_access:canUpdateSelf(ctx.session_user, target, ctx.time)
	ctx.reset_error = message
	ctx.meta_tags.title = "Manage account"
	local signed = self:getSignedSession(req, ctx)
	if signed and not signed.csrf_token then
		-- Upgrade a valid legacy signed cookie to include a CSRF token.
		self.sessions:set(res.headers, signed)
	end
	ctx.csrf_token = signed and signed.csrf_token
	self.views:render_send(res, "sea/access/http/admin_user.etlua", ctx, true)
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AdminUsersResource:getAccount(req, res, ctx)
	if not self:authorize(res, ctx) then return end
	local target = self:findTarget(res, ctx)
	if not target then return end
	self:renderAccount(req, res, ctx, target)
end

---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
function AdminUsersResource:resetPassword(req, res, ctx)
	if not self:authorize(res, ctx) then return end
	local target = self:findTarget(res, ctx)
	if not target then return end
	if not self.users.users_access:canResetPassword(ctx.session_user, target, ctx.time) then
		res.status = 403
		self:renderAccount(req, res, ctx, target, "You cannot reset this account's password.")
		return
	end

	local fields = http_util.get_form(req)
	local signed = self:getSignedSession(req, ctx)
	if not fields or not signed or not self.sessions:validate_csrf_token(signed, fields.csrf_token) then
		res.status = 403
		self:renderAccount(req, res, ctx, target, "Invalid form or expired session. Reload the page and try again.")
		return
	end

	local new_password = fields.new_password
	local admin_password = fields.admin_password
	if fields.confirm_new_password ~= new_password then
		self:renderAccount(req, res, ctx, target, "The new passwords do not match.")
		return
	end
	if fields.confirm_target ~= "yes" then
		self:renderAccount(req, res, ctx, target, "Confirm that you want to reset the selected account.")
		return
	end

	-- No request body or password values are passed to templates or logs.
	local ok, updated, err = pcall(self.users.adminResetPassword, self.users,
		ctx.session, os.time(), target.id, admin_password, new_password)
	if not ok then
		res.status = 500
		print(("admin password reset failed actor=%d target=%d"):format(ctx.session_user.id, target.id))
		self:renderAccount(req, res, ctx, target, "The password reset could not be completed. Try again.")
		return
	end
	if not updated then
		if err == "invalid new password" then
			self:renderAccount(req, res, ctx, target, "Use a new password of 8–64 characters and no more than 72 UTF-8 bytes.")
		elseif err == "invalid credentials" then
			self:renderAccount(req, res, ctx, target, "Your administrator password is incorrect.")
		else
			res.status = 403
			self:renderAccount(req, res, ctx, target, "You cannot reset this account's password.")
		end
		return
	end

	print(("admin password reset actor=%d target=%d time=%d"):format(ctx.session_user.id, updated.id, ctx.time))
	local location = ("/admin/users/%d?password_reset=1"):format(updated.id)
	if not pcall(self.bancho.disconnectUser, self.bancho, updated.id) then
		print(("admin password reset Bancho logout failed actor=%d target=%d"):format(ctx.session_user.id, updated.id))
		location = location .. "&bancho_logout_warning=1"
	end
	res.status = 303
	res.headers:set("Location", location)
end

return AdminUsersResource
