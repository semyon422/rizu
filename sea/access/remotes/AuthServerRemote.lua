local class = require("class")
local table_util = require("table_util")
local UserInsecure = require("sea.access.UserInsecure")
local Session = require("sea.access.Session")
local User = require("sea.access.User")

---@class sea.AuthServerRemote: sea.IServerRemoteContext
---@operator call: sea.AuthServerRemote
local AuthServerRemote = class()

---@param users sea.Users
---@param sessions web.Sessions
---@param user_connections sea.UserConnections
---@param on_auth? fun(peer: sea.Peer, old_user: sea.User)
function AuthServerRemote:new(users, sessions, user_connections, on_auth)
	self.users = users
	self.sessions = sessions
	self.user_connections = user_connections
	self.on_auth = on_auth
end

---@return sea.Session?
function AuthServerRemote:checkSession()
	return self.users:checkSession(self.session)
end

local function clear_copy(src, dst)
	table_util.clear(dst)
	table_util.copy(src, dst)
end

---@return sea.Session?
function AuthServerRemote:updateSession()
	local session = self.users:updateSession(self.user, self.session)
	if session then
		clear_copy(session, self.session)
	end
	return session
end

---@private
---@param user sea.User
---@param session sea.Session
function AuthServerRemote:setAccount(user, session)
	local old_user = table_util.copy(self.user, User())
	clear_copy(session, self.session)
	clear_copy(user, self.user)
	self.user_connections:heartbeat(self.peer_id, self.user.id)
	if self.on_auth then
		self.on_auth(self.peer, old_user)
	end
end

---@param token string
---@return boolean?
---@return string?
function AuthServerRemote:loginByToken(token)
	if type(token) ~= "string" then return nil, "invalid token" end
	local session_data, err = self.sessions:decode(token)
	if not session_data then
		return nil, err
	end

	-- Web session signing adds this field, but it is not part of sea.Session.
	---@cast session_data {[string]: any}
	session_data.csrf_token = nil
	local ok, err = Session.validate(session_data)
	if not ok then
		return nil, err
	end

	---@cast session_data +sea.Session

	local session = self.users:checkSession(session_data)
	if not session then
		return nil, "invalid session"
	end

	local user = self.users:getUser(session.user_id)
	if user:isAnon() then return nil, "invalid session" end
	self:setAccount(user, session)
	return true
end

---@param email string
---@param password string
---@return {session: sea.Session, user: sea.User, token: string}?
---@return string?
function AuthServerRemote:login(email, password)
	local user = UserInsecure()
	user.email = email
	user.password = password

	local su, err = self.users:login(self.user, self.ip, os.time(), user)
	if not su then
		return nil, err
	end

	self:setAccount(su.user, su.session)
	return {
		session = su.session,
		user = su.user,
		token = self.sessions:encode(su.session),
	}
end

---@return true?
---@return string?
function AuthServerRemote:logout()
	local ok, err = self.users:logout(self.user, self.session.id)
	if not ok then
		return nil, err
	end
	self:setAccount(User(), Session())
	return true
end

return AuthServerRemote
