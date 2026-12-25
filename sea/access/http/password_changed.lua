--- Password hashes and Sea session/code revocation have already committed.
--- Finish by ending the independent Bancho session and making the browser
--- sign in again rather than sending an expired cookie back to settings.
---@param req web.IRequest
---@param res web.IResponse
---@param ctx sea.RequestContext
---@param sessions web.Sessions
---@param bancho bancho.server.BanchoServer
---@param user_id integer
return function(req, res, ctx, sessions, bancho, user_id)
	local location = "/login?password_changed=1"
	if not pcall(bancho.disconnectUser, bancho, user_id) then
		print(("password change Bancho logout failed user=%d"):format(user_id))
		location = location .. "&bancho_logout_warning=1"
	end
	-- Do not remove an unrelated account's cookie if it used a recovery code
	-- belonging to a different account.
	if ctx.session_user:isAnon() or ctx.session_user.id == user_id then
		sessions:set(res.headers, {}, 0)
	end
	if req.headers:get("HX-Request") == "true" then
		res.headers:set("HX-Redirect", location)
	else
		res.status = 303
		res.headers:set("Location", location)
	end
end
