local class = require("class")
local UsersAccess = require("sea.access.access.UsersAccess")
local User = require("sea.access.User")
local UserInsecure = require("sea.access.UserInsecure")
local UserLocation = require("sea.access.UserLocation")
local Session = require("sea.access.Session")
local SessionInsecure = require("sea.access.SessionInsecure")
local AuthCode = require("sea.access.AuthCode")
local BanchoCredentials = require("sea.access.BanchoCredentials")
local types = require("sea.shared.types")
local digest = require("digest")

---@class sea.Users
---@operator call: sea.Users
local Users = class()

Users.is_login_enabled = true
Users.is_register_enabled = true
Users.ip_register_delay = 24 * 60 * 60

---@param users_repo sea.UsersRepo
---@param password_hasher sea.IPasswordHasher
---@param email_sender? sea.IEmailSender
---@param bancho_credentials? sea.BanchoCredentials
function Users:new(users_repo, password_hasher, email_sender, bancho_credentials)
	self.users_repo = users_repo
	self.password_hasher = password_hasher
	self.email_sender = email_sender
	self.users_access = UsersAccess()
	self.bancho_credentials = bancho_credentials or BanchoCredentials(users_repo)
end

---@param order string?
---@param limit integer?
---@param offset integer?
---@return sea.User[]
function Users:getUsers(order, limit, offset)
	return self.users_repo:getUsers(order, limit, offset)
end

---@return integer
function Users:getUsersCount()
	return self.users_repo:getUsersCount()
end

---@alias sea.Users.Metric "chartmetas_count"|"chartplays_count"|"play_time"

---@param page integer
---@param per_page integer
---@param search string?
---@param metric sea.Users.Metric?
---@return sea.User[]
---@return integer total
---@return integer pages
---@return integer page
function Users:getPublicPage(page, per_page, search, metric)
	local total = self.users_repo:getUsersCount(search)
	local pages = math.ceil(total / per_page)
	page = math.max(1, math.min(page, pages))
	local users = self.users_repo:getPublicUsers(search, metric, per_page, (page - 1) * per_page)
	return users, total, pages, page
end

---@param id integer?
---@return sea.User
function Users:getUser(id)
	if not id then
		return User()
	end
	local user = self.users_repo:getUser(id)
	if not user then
		return User()
	end
	return user
end

---@param name string
---@return sea.User?
function Users:findUserByName(name)
	return self.users_repo:findUserByName(name)
end

---@private
---@param user sea.User
---@param ip string
---@param time integer
---@param is_register boolean
---@return sea.Session
function Users:createSession(user, ip, time, is_register)
	local values = SessionInsecure()
	values.user_id = user.id
	values.active = true
	values.ip = ip
	values.created_at = time
	values.updated_at = time
	local session = assert(self.users_repo:createSession(values))

	local location = self.users_repo:getUserLocation(user.id, ip)
	if location then
		location.sessions_count = location.sessions_count + 1
		location.updated_at = time
		assert(self.users_repo:updateUserLocation(location))
	else
		location = UserLocation()
		location.user_id = user.id
		location.ip = ip
		location.created_at = time
		location.updated_at = time
		location.is_register = is_register
		location.sessions_count = 1
		assert(self.users_repo:createUserLocation(location))
	end
	return session
end

---@param _ sea.User
---@param ip string
---@param time integer
---@param user_values sea.UserInsecure
---@return {session: sea.Session, user: sea.User}?
---@return string?
function Users:register(_, ip, time, user_values)
	if not self.is_register_enabled then
		return nil, "disabled"
	end

	local valid, err = user_values:validateRegister()
	if not valid then return nil, err end

	local location = self.users_repo:getRecentRegisterUserLocation(ip)
	if location and location.created_at + self.ip_register_delay > time then
		return nil, "rate_exceeded"
	end
	local user = UserInsecure()
	user.name = user_values.name
	user.email = user_values.email:lower()
	user.password = self.password_hasher:digest(user_values.password)
	user.latest_activity = time
	user.created_at = time

	local bancho_hash = self.bancho_credentials:digest(user_values.password)
	return self.users_repo:credentialTransaction(function()
		if self.users_repo:findUserByEmail(user.email) then return nil, "email_taken" end
		if self.users_repo:findUserByName(user.name) then return nil, "name_taken" end

		local user = self.users_repo:createUser(user)
		assert(self.bancho_credentials:saveHash(user.id, bancho_hash, time))

		return {session = self:createSession(user, ip, time, true), user = user}
	end)
end

---@param _ sea.User
---@param ip string
---@param time integer
---@param user_values sea.UserInsecure
---@return {session: sea.Session, user: sea.User}?
---@return "disabled"|"invalid_credentials"?
function Users:login(_, ip, time, user_values)
	if not self.is_login_enabled then
		return nil, "disabled"
	end

	local email, password = user_values.email, user_values.password
	if type(email) ~= "string" or not email:find("@") or email:find("%z") or not types.current_password(password) then
		return nil, "invalid_credentials"
	end
	local user = self.users_repo:findUserInsecureByEmail(email)
	if not user or not self.password_hasher:verify(password, user.password) then
		return nil, "invalid_credentials"
	end

	-- Only older accounts need a Bancho credential on first login.
	---@type string?
	local bancho_hash
	if not self.users_repo:getBanchoCredential(user.id) then
		bancho_hash = self.bancho_credentials:digest(password)
	end
	return self.users_repo:credentialTransaction(function()
		local current = self.users_repo:getUserInsecure(user.id)
		if not current or current.email ~= user.email or current.password ~= user.password then
			return nil, "invalid_credentials"
		end
		if bancho_hash then
			assert(self.bancho_credentials:saveHash(user.id, bancho_hash, time))
		end
		local user = current:hideCredentials()

		return {session = self:createSession(user, ip, time, false), user = user}
	end)
end

---@param user sea.User
---@param session_id integer?
---@return true?
---@return string?
function Users:logout(user, session_id)
	if user:isAnon() or not session_id then
		return nil, "not allowed"
	end

	local session = self.users_repo:getSession(session_id)
	if not session then
		return nil, "not found"
	end

	if session.user_id ~= user.id then
		return nil, "not allowed"
	end

	session.active = false
	self.users_repo:updateSession(session)

	return true
end

---@param user sea.User
---@param user_update sea.UserUpdate
---@param time integer
---@return sea.User?
---@return string?
function Users:updateUser(user, user_update, time)
	if not user_update.id then
		return nil, "not found"
	end

	local target_user = self.users_repo:getUser(user_update.id)

	if not target_user then
		return nil, "not found"
	end

	if not self.users_access:canUpdateSelf(user, target_user, time) then
		return nil, "not allowed"
	end

	if not self.users_access:canUpdateNameGradient(user, target_user, time) then
		user_update.enable_gradient = false
	end

	return self.users_repo:updateUser(user_update)
end

---@private
---@param user sea.User
---@param password string
---@return string?, string?
function Users:verifyPassword(user, password)
	if user:isAnon() then
		return nil, "not allowed"
	end
	local account = self.users_repo:getUserInsecure(user.id)
	if not account then
		return nil, "not found"
	end
	if not types.current_password(password) or not self.password_hasher:verify(password, account.password) then
		return nil, "invalid credentials"
	end
	return account.password
end

---@param user sea.User
---@param current_password string
---@param new_email string
---@param time integer
---@return sea.User?, string?
function Users:updateEmail(user, current_password, new_email, time)
	local hash, err = self:verifyPassword(user, current_password)
	if not hash then return nil, err end
	if not types.email(new_email) then return nil, "invalid email" end
	new_email = new_email:lower()
	return self.users_repo:credentialTransaction(function()
		local existing = self.users_repo:findUserByEmail(new_email)
		if existing and existing.id ~= user.id then return nil, "email_taken" end
		local updated = self.users_repo:updateUserEmail(user.id, hash, new_email)
		if not updated then return nil, "invalid credentials" end
		self.users_repo:revokePasswordResetCodes(user.id)
		return updated
	end)
end

---@private
---@param user_id integer
---@param password_hash string
---@param bancho_hash string
---@param time integer
---@param expected_hash string?
---@return sea.User?
function Users:applyPasswordChange(user_id, password_hash, bancho_hash, time, expected_hash)
	local updated = self.users_repo:updateUserPassword(user_id, password_hash, expected_hash)
	if not updated then return end
	assert(self.bancho_credentials:saveHash(user_id, bancho_hash, time))
	self.users_repo:revokeSessions(user_id)
	self.users_repo:revokePasswordResetCodes(user_id)
	return updated
end

---@param user sea.User
---@param current_password string
---@param new_password string
---@param time integer
---@return sea.User?, string?
function Users:updatePassword(user, current_password, new_password, time)
	if not types.password(new_password) then return nil, "invalid new password" end
	local hash, err = self:verifyPassword(user, current_password)
	if not hash then return nil, err end
	local password_hash = self.password_hasher:digest(new_password)
	local bancho_hash = self.bancho_credentials:digest(new_password)
	return self.users_repo:credentialTransaction(function()
		local updated = self:applyPasswordChange(user.id, password_hash, bancho_hash, time, hash)
		if not updated then return nil, "invalid credentials" end
		return updated
	end)
end

---@param session sea.Session
---@param time integer
---@param target_user_id integer
---@param admin_password string
---@param new_password string
---@return sea.User?, string?
function Users:adminResetPassword(session, time, target_user_id, admin_password, new_password)
	if not types.password(new_password) then
		return nil, "invalid new password"
	end
	if not types.current_password(admin_password) then
		return nil, "invalid credentials"
	end

	if not session.id or not session.user_id then return nil, "not allowed" end
	local admin = self.users_repo:getUserInsecure(session.user_id)
	if not admin or admin.is_banned or not admin:hasRole("admin", time) then
		return nil, "not allowed"
	end
	if not self.password_hasher:verify(admin_password, admin.password) then
		return nil, "invalid credentials"
	end
	local password_hash = self.password_hasher:digest(new_password)
	local bancho_hash = self.bancho_credentials:digest(new_password)

	return self.users_repo:credentialTransaction(function()
		-- Credentials, roles and the signed-in session can change during verification.
		local active = self:checkSession(session)
		local current = self.users_repo:getUserInsecure(admin.id)
		local target = self:getUser(target_user_id)
		if not active or not current or current.password ~= admin.password
			or not self.users_access:canResetPassword(current, target, time) then
			return nil, "not allowed"
		end

		return assert(self:applyPasswordChange(target.id, password_hash, bancho_hash, time))
	end)
end

---@param time integer
---@param code string
---@param new_password string
---@return sea.User?, string?
function Users:updatePasswordUsingCode(time, code, new_password)
	if not types.password(new_password) then return nil, "invalid new password" end
	if type(code) ~= "string" or #code > 32 or not code:match("^%x+$") then return nil, "code not found" end
	-- Previously issued and manually created codes are stored directly.
	local auth_code = self.users_repo:getAuthCode("sha256:" .. digest.hash("sha256", code, true))
		or self.users_repo:getAuthCode(code)
	if not auth_code or auth_code.type ~= "password_reset" then
		return nil, "code not found"
	elseif auth_code.used then
		return nil, "code used"
	elseif auth_code.expires_at <= time then
		return nil, "code expired"
	end

	local user = self:getUser(auth_code.user_id)
	if user:isAnon() then
		return nil, "invalid user"
	end

	local password_hash = self.password_hasher:digest(new_password)
	local bancho_hash = self.bancho_credentials:digest(new_password)
	return self.users_repo:credentialTransaction(function()
		if not self.users_repo:consumeAuthCode(auth_code.code) then
			return nil, "code used"
		end
		return assert(self:applyPasswordChange(user.id, password_hash, bancho_hash, time))
	end)
end

---@param user sea.User
---@param time integer
---@param target_user_id integer
---@param is_banned boolean
---@return sea.User?
---@return string?
function Users:updateBanned(user, time, target_user_id, is_banned)
	if user.id == target_user_id then
		return nil, "not allowed"
	end

	local target_user = self.users_repo:getUser(target_user_id)
	if not target_user then
		return nil, "not found"
	end

	local can, err = self.users_access:canUpdate(user, target_user, time)
	if not can then
		return nil, "not allowed"
	end

	target_user.is_banned = is_banned
	target_user = self.users_repo:updateUser(target_user)

	return target_user
end

---@param id integer?
---@return sea.Session?
function Users:getSession(id)
	if not id then
		return Session()
	end
	local session = self.users_repo:getSession(id)
	if not session then
		return Session()
	end
	return session
end

---@param req_session sea.Session
---@return sea.Session?
function Users:checkSession(req_session)
	local session = self:getSession(req_session.id)
	if not session or not session.active or session.user_id ~= req_session.user_id
		or session.updated_at ~= req_session.updated_at then
		return
	end
	return session
end

---@param user sea.User
---@param session sea.Session
---@return sea.Session?
function Users:updateSession(user, session)
	if user:isAnon() then
		return
	end

	if session.user_id ~= user.id then
		return
	end

	-- Never write an old active=true session back after it has been revoked.
	return self.users_repo:refreshActiveSession(session.id, user.id, os.time())
end

---@param user sea.User
---@param ip string
---@param time integer
---@param target_user_id integer?
---@param _type sea.AuthCodeType
---@param duration integer
---@return sea.AuthCode?
---@return string?
function Users:createAuthCode(user, ip, time, target_user_id, _type, duration)
	local can = self.users_access:canCreateAuthCode(user, time)
	if not can then
		return nil, "not allowed"
	end

	local auth_code = AuthCode()
	auth_code.user_id = target_user_id
	auth_code.type = _type
	auth_code.created_at = time
	auth_code.expires_at = time + duration
	auth_code.ip = ip

	auth_code = self.users_repo:createAuthCode(auth_code)

	return auth_code
end

---@param ip string
---@param email string
---@param time integer
---@param duration integer
---@param rate_limit integer
---@return string?
---@return string?
function Users:createAndSendPasswordResetAuthCode(ip, email, time, duration, rate_limit)
	local sender = self.email_sender
	if not sender then return nil, "disabled" end
	if not types.email(email) then return nil, "invalid email" end

	local account = self.users_repo:findUserInsecureByEmail(email)
	if not account then return nil, "user not found" end
	local recent = self.users_repo:getRecentPasswordReset(ip, account.id)
	if recent and recent.created_at + rate_limit > time then
		return nil, "rate limit"
	end

	local auth_code = AuthCode()
	auth_code.user_id = account.id
	auth_code.type = "password_reset"
	auth_code.created_at = time
	auth_code.expires_at = time + duration
	auth_code.ip = ip
	local code = auth_code.code
	auth_code.code = "sha256:" .. digest.hash("sha256", code, true)
	auth_code = self.users_repo:createAuthCode(auth_code)

	local ok, sent = pcall(sender.send, sender, account.email, "Password reset code: " .. code)
	if not ok or not sent then
		self.users_repo:deleteAuthCode(auth_code.id)
		return nil, "delivery failed"
	end
	return code
end

return Users
