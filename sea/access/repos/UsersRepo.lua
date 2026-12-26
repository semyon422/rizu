local class = require("class")
local table_util = require("table_util")
local sql_util = require("rdb.sql_util")
local UserRole = require("sea.access.UserRole")

---@class sea.UsersRepo
---@operator call: sea.UsersRepo
local UsersRepo = class()

---@param models rdb.Models
function UsersRepo:new(models)
	self.models = models
end

---@param order string?
---@param limit integer?
---@param offset integer?
---@return sea.User[]
function UsersRepo:getUsers(order, limit, offset)
	---@type rdb.Options
	local options = {
		limit = limit,
		offset = offset,
	}
	if order then
		options.order = {sql_util.escape_identifier(order) .. " DESC"}
	end
	local users = self.models.users:select(nil, options)
	self.models.users:preload(users, "user_roles")
	return users
end

---@param search string?
---@return rdb.Conditions?
local function name_filter(search)
	if search and search ~= "" then
		return {[{"instr(lower(name), lower(?)) > 0"}] = search}
	end
end

---@param search string?
---@return integer
function UsersRepo:getUsersCount(search)
	return self.models.users:count(name_filter(search))
end

---@param search string?
---@param metric sea.Users.Metric?
---@param limit integer
---@param offset integer
---@return sea.User[]
function UsersRepo:getPublicUsers(search, metric, limit, offset)
	local columns = {"id", "name", "country_code", "avatar"}
	local order = {"name COLLATE NOCASE", "id"}
	if metric then
		columns = {"id", "name", "country_code", "avatar", "enable_gradient", "color_left", "color_right", sql_util.escape_identifier(metric)}
		order = {sql_util.escape_identifier(metric) .. " DESC", "id"}
	end
	return self.models.users:select(name_filter(search), {
		columns = columns, order = order, limit = limit, offset = offset,
	})
end

---@return sea.UserInsecure[]
function UsersRepo:getUsersInsecure()
	local users = self.models.users_insecure:select()
	self.models.users:preload(users, "user_roles")
	return users
end

---@param id integer
---@return sea.User?
function UsersRepo:getUser(id)
	local user = self.models.users:find({id = assert(id)})
	self.models.users:preload({user}, "user_roles")
	return user
end

--- Fetch multiple users by ID in a single query.
---@param ids integer[]
---@return sea.User[]
function UsersRepo:getUsersByIds(ids)
	if #ids == 0 then
		return {}
	end
	local users = self.models.users:select({id__in = ids})
	self.models.users:preload(users, "user_roles")
	return users
end

---@param id integer
---@return sea.UserInsecure?
function UsersRepo:getUserInsecure(id)
	local user = self.models.users_insecure:find({id = assert(id)})
	self.models.users:preload({user}, "user_roles")
	return user
end

---@param email string
---@return sea.User?
function UsersRepo:findUserByEmail(email)
	return self.models.users:find({[{"email = ? COLLATE NOCASE"}] = assert(email)})
end

---@param email string
---@return sea.UserInsecure?
function UsersRepo:findUserInsecureByEmail(email)
	local users = self.models.users_insecure
	-- Preserve exact matches for legacy accounts that differ only by case.
	local exact = users:find({email = assert(email)})
	if exact then return exact end
	local matches = users:select({[{"email = ? COLLATE NOCASE"}] = email}, {limit = 2})
	if #matches == 1 then return matches[1] end
end

---@param name string
---@return sea.User?
function UsersRepo:findUserByName(name)
	return self.models.users:find({name = assert(name)})
end

---@param user sea.User
---@return sea.User
function UsersRepo:createUser(user)
	return self.models.users:create(user)
end

---@param user sea.User | sea.UserUpdate
---@return sea.User
function UsersRepo:updateUser(user)
	return self.models.users:update(user, {id = assert(user.id)})[1]
end

---@param id integer
---@param password_hash string
---@param current_hash string?
---@return sea.User?
function UsersRepo:updateUserPassword(id, password_hash, current_hash)
	return self.models.users:update({password = password_hash}, {id = assert(id), password = current_hash})[1]
end

---@param id integer
---@param current_hash string
---@param email string
---@return sea.User?
function UsersRepo:updateUserEmail(id, current_hash, email)
	return self.models.users:update({email = email}, {id = assert(id), password = assert(current_hash)})[1]
end

---@param id integer
---@return sea.User?
function UsersRepo:deleteUser(id)
	return self.models.users:delete({id = assert(id)})[1]
end

--------------------------------------------------------------------------------

---@param user_id integer
---@return sea.BanchoCredential?
function UsersRepo:getBanchoCredential(user_id)
	return self.models.bancho_credentials:find({user_id = assert(user_id)})
end

---@param bancho_credential sea.BanchoCredential
---@return sea.BanchoCredential
function UsersRepo:createBanchoCredential(bancho_credential)
	return self.models.bancho_credentials:create(bancho_credential)
end

---@param bancho_credential sea.BanchoCredential
---@return sea.BanchoCredential
function UsersRepo:updateBanchoCredential(bancho_credential)
	return self.models.bancho_credentials:update(bancho_credential, {user_id = assert(bancho_credential.user_id)})[1]
end

---@param user_id integer
---@return sea.BanchoCredential?
function UsersRepo:deleteBanchoCredential(user_id)
	return self.models.bancho_credentials:delete({user_id = assert(user_id)})[1]
end

---@param user_id integer
---@return sea.BanchoUserSettings?
function UsersRepo:getBanchoUserSettings(user_id)
	return self.models.bancho_user_settings:find({user_id = assert(user_id)})
end

---@param bancho_user_settings sea.BanchoUserSettings
---@return sea.BanchoUserSettings
function UsersRepo:createBanchoUserSettings(bancho_user_settings)
	return self.models.bancho_user_settings:create(bancho_user_settings)
end

---@param bancho_user_settings sea.BanchoUserSettings
---@return sea.BanchoUserSettings
function UsersRepo:updateBanchoUserSettings(bancho_user_settings)
	return self.models.bancho_user_settings:update(bancho_user_settings, {user_id = assert(bancho_user_settings.user_id)})[1]
end

---@param user_id integer
---@return sea.BanchoUserSettings?
function UsersRepo:deleteBanchoUserSettings(user_id)
	return self.models.bancho_user_settings:delete({user_id = assert(user_id)})[1]
end

---@param user_id integer
---@return integer[]
function UsersRepo:getUserFriends(user_id)
	local rows = self.models.user_friends:select({user_id = assert(user_id)})
	local ids = {}
	for _, row in ipairs(rows) do
		table.insert(ids, row.friend_id)
	end
	return ids
end

---@param user_id integer
---@param friend_id integer
---@return boolean
function UsersRepo:addUserFriend(user_id, friend_id)
	local row = self.models.user_friends:create({user_id = user_id, friend_id = friend_id})
	return row ~= nil
end

---@param user_id integer
---@param friend_id integer
---@return boolean
function UsersRepo:removeUserFriend(user_id, friend_id)
	local rows = self.models.user_friends:delete({user_id = user_id, friend_id = friend_id})
	return #rows > 0
end

---@param user_id integer
---@param friend_id integer
---@return boolean
function UsersRepo:isUserFriend(user_id, friend_id)
	local row = self.models.user_friends:find({user_id = user_id, friend_id = friend_id})
	return row ~= nil
end

---@param user_id integer
---@return integer[]
function UsersRepo:getUserOsuFavourites(user_id)
	local rows = self.models.user_osu_favourites:select({user_id = assert(user_id)})
	local ids = {}
	for _, row in ipairs(rows) do
		table.insert(ids, row.set_id)
	end
	return ids
end

---@param user_id integer
---@param set_id integer
---@return boolean
function UsersRepo:addUserOsuFavourite(user_id, set_id)
	local row = self.models.user_osu_favourites:create({user_id = user_id, set_id = set_id})
	return row ~= nil
end

---@param user_id integer
---@param set_id integer
---@return boolean
function UsersRepo:removeUserOsuFavourite(user_id, set_id)
	local rows = self.models.user_osu_favourites:delete({user_id = user_id, set_id = set_id})
	return #rows > 0
end

--------------------------------------------------------------------------------

---@param user_id integer
---@return sea.UserRole[]
function UsersRepo:getUserRoles(user_id)
	return self.models.user_roles:select({
		user_id = assert(user_id),
	})
end

---@param user_id integer
---@param role sea.Role
---@return sea.UserRole?
function UsersRepo:getUserRole(user_id, role)
	return self.models.user_roles:find({
		user_id = assert(user_id),
		role = assert(role),
	})
end

---@param user_role sea.UserRole
---@return sea.UserRole
function UsersRepo:createUserRole(user_role)
	return self.models.user_roles:create(user_role)
end

---@param user_role sea.UserRole
---@return sea.UserRole
function UsersRepo:updateUserRole(user_role)
	return self.models.user_roles:update(user_role, {id = assert(user_role.id)})[1]
end

---@param user_role sea.UserRole
---@return sea.UserRole
function UsersRepo:updateUserRoleFull(user_role)
	local values = sql_util.null_keys(UserRole.struct)
	table_util.copy(user_role, values)
	return self.models.user_roles:update(values, {id = assert(user_role.id)})[1]
end

---@param user_role sea.UserRole
---@return sea.UserRole
function UsersRepo:deleteUserRole(user_role)
	return self.models.user_roles:delete({id = assert(user_role.id)})
end

--------------------------------------------------------------------------------

---@param user_id integer
---@return sea.UserBadge[]
function UsersRepo:getUserBadges(user_id)
	return self.models.user_badges:select({user_id = assert(user_id)})
end

---@param user_badge sea.UserBadge
function UsersRepo:createUserBadge(user_badge)
	return self.models.user_badges:create(user_badge)
end

---@param user_badge sea.UserBadge
---@return sea.UserBadge?
function UsersRepo:deleteUserBadge(user_badge)
	return self.models.user_badges:delete(user_badge)[1]
end

--------------------------------------------------------------------------------

---@param user_id integer
---@return sea.UserLocation[]
function UsersRepo:getUserLocations(user_id)
	return self.models.user_locations:select({
		user_id = assert(user_id),
	})
end

---@param user_id integer
---@param ip string
---@return sea.UserLocation?
function UsersRepo:getUserLocation(user_id, ip)
	return self.models.user_locations:find({
		user_id = assert(user_id),
		ip = assert(ip),
	})
end

---@param ip string
---@return sea.UserLocation?
function UsersRepo:getRecentRegisterUserLocation(ip)
	return self.models.user_locations:find({
		ip = assert(ip),
		is_register = true,
	}, {order = {"created_at DESC"}})
end

---@param user_location sea.UserLocation
---@return sea.UserLocation?
function UsersRepo:createUserLocation(user_location)
	return self.models.user_locations:create(user_location)
end

---@param user_location sea.UserLocation
---@return sea.UserLocation?
function UsersRepo:updateUserLocation(user_location)
	return self.models.user_locations:update(user_location, {id = assert(user_location.id)})[1]
end

--------------------------------------------------------------------------------

---@param user_id integer
---@return sea.Session[]
function UsersRepo:getSessions(user_id)
	return self.models.sessions:select({user_id = assert(user_id)})
end

---@param user_id integer
---@return sea.Session[]
function UsersRepo:getSessionsInsecure(user_id)
	return self.models.sessions_insecure:select({user_id = assert(user_id)})
end

---@param id integer
---@return sea.Session?
function UsersRepo:getSession(id)
	return self.models.sessions:find({id = assert(id)})
end

---@param id integer
---@return sea.SessionInsecure?
function UsersRepo:getSessionInsecure(id)
	return self.models.sessions_insecure:find({id = assert(id)})
end

---@param session sea.Session
---@return sea.Session?
function UsersRepo:createSession(session)
	return self.models.sessions:create(session)
end

---@param session sea.Session
---@return sea.Session?
function UsersRepo:updateSession(session)
	return self.models.sessions:update(session, {id = assert(session.id)})[1]
end

--------------------------------------------------------------------------------

--- Serialize authentication/credential writes so a concurrent login or
--- self-service recovery cannot restore credentials after an admin reset.
---@generic T
---@param callback fun(): T?, string?
---@return T?, string?
function UsersRepo:credentialTransaction(callback)
	local orm = self.models._orm
	orm:begin("immediate")
	local ok, result, err = pcall(callback)
	if ok then
		local committed, commit_err = pcall(orm.commit, orm)
		if committed then return result, err end
		orm.db:exec("ROLLBACK")
		error(commit_err, 0)
	end
	orm.db:exec("ROLLBACK")
	error(result, 0)
end

---@param user_id integer
function UsersRepo:revokeSessions(user_id)
	self.models.sessions:update({active = false}, {user_id = assert(user_id), active = true})
end

---@param user_id integer
function UsersRepo:revokePasswordResetCodes(user_id)
	self.models.auth_codes:update({used = true}, {user_id = assert(user_id), type = "password_reset", used = false})
end

---@param id integer
---@param user_id integer
---@param time integer
---@return sea.Session?
function UsersRepo:refreshActiveSession(id, user_id, time)
	return self.models.sessions:update({updated_at = time}, {id = assert(id), user_id = assert(user_id), active = true})[1]
end

---@param code string
---@return sea.AuthCode?
function UsersRepo:getAuthCode(code)
	return self.models.auth_codes:find({code = assert(code)})
end

---@param ip string
---@param user_id integer
---@return sea.AuthCode?
function UsersRepo:getRecentPasswordReset(ip, user_id)
	return self.models.auth_codes:find({
		type = "password_reset",
		{"or", ip = ip, user_id = user_id},
	}, {order = {"created_at DESC"}})
end

---@param auth_code sea.AuthCode
---@return sea.AuthCode
function UsersRepo:createAuthCode(auth_code)
	return self.models.auth_codes:create(auth_code)
end

---@param code string
---@return sea.AuthCode?
function UsersRepo:consumeAuthCode(code)
	return self.models.auth_codes:update({used = true}, {code = assert(code), used = false})[1]
end

---@param id integer
---@return sea.AuthCode?
function UsersRepo:deleteAuthCode(id)
	return self.models.auth_codes:delete({id = assert(id)})[1]
end

--------------------------------------------------------------------------------

---@param user_id integer
function UsersRepo:updateUserSubmissionAggregates(user_id)
	self.models._orm.db:query([[
		UPDATE users SET
			latest_activity = COALESCE((
				SELECT MAX(submitted_at) FROM chartplays WHERE user_id = ? AND compute_state = 1
			), latest_activity),
			chartplays_count = (SELECT COUNT(*) FROM chartplays WHERE user_id = ? AND compute_state = 1),
			chartmetas_count = (SELECT COUNT(*) FROM (
				SELECT hash, `index` FROM chartplays WHERE user_id = ? AND compute_state = 1 GROUP BY hash, `index`
			)),
			chartdiffs_count = (SELECT COUNT(*) FROM (
				SELECT hash, `index`, modifiers, rate, mode FROM chartplays
				WHERE user_id = ? AND compute_state = 1 GROUP BY hash, `index`, modifiers, rate, mode
			)),
			play_time = COALESCE((
				SELECT SUM(1000.0 * chartdiffs.duration / chartdiffs.rate) FROM chartplays
				INNER JOIN chartdiffs ON
					chartplays.hash = chartdiffs.hash AND chartplays.`index` = chartdiffs.`index` AND
					chartplays.modifiers = chartdiffs.modifiers AND chartplays.rate = chartdiffs.rate AND
					chartplays.mode = chartdiffs.mode
				WHERE chartplays.user_id = ? AND chartplays.compute_state = 1
			), 0),
			chartfiles_upload_size = COALESCE((
				SELECT SUM(size) FROM chartfiles WHERE creator_id = ?
			), 0)
		WHERE id = ?
	]], {
		user_id,
		user_id,
		user_id,
		user_id,
		user_id,
		user_id,
		user_id,
	})
end

-- Commit together with the corresponding user_aggregates effect completion.
---@param user_id integer
---@param size integer
function UsersRepo:addChartplayUploadSize(user_id, size)
	assert(size >= 0 and size % 1 == 0, "upload size must be a nonnegative integer")
	self.models._orm.db:query([[
		UPDATE users SET chartplays_upload_size = chartplays_upload_size + ? WHERE id = ?
	]], {size, user_id})
end

---@param reset_before boolean?
function UsersRepo:updateChartmetasCount(reset_before)
	if reset_before then
		self.models._orm.db:query([[
			UPDATE users
			SET chartmetas_count = 0
		]])
	end
	self.models._orm.db:query([[
		UPDATE users
		SET chartmetas_count = count
		FROM (
			SELECT
				COUNT(*) OVER (PARTITION BY user_id) AS count,
				user_id
			FROM chartplays
			INNER JOIN chartmetas ON
				chartplays.hash = chartmetas.hash AND
				chartplays.`index` = chartmetas.`index`
			GROUP BY chartmetas.id
		) AS chartplays
		WHERE users.id == user_id
	]])
end

---@param reset_before boolean?
function UsersRepo:updateChartplaysCount(reset_before)
	if reset_before then
		self.models._orm.db:query([[
			UPDATE users
			SET chartplays_count = 0
		]])
	end
	self.models._orm.db:query([[
		UPDATE users
		SET chartplays_count = chartplays.count
		FROM (
			SELECT
				COUNT(*) AS count,
				user_id
			FROM chartplays
			GROUP BY user_id
		) AS chartplays
		WHERE chartplays.user_id = users.id
	]])
end

---@param reset_before boolean?
function UsersRepo:updatePlayTime(reset_before)
	if reset_before then
		self.models._orm.db:query([[
			UPDATE users
			SET play_time = 0
		]])
	end
	self.models._orm.db:query([[
		UPDATE users
		SET play_time = duration
		FROM (
			SELECT
				SUM(1000.0 * chartdiffs.duration / chartdiffs.rate) AS duration,
				user_id
			FROM chartplays
			INNER JOIN chartdiffs ON
				chartplays.hash = chartdiffs.hash AND
				chartplays.`index` = chartdiffs.`index` AND
				chartplays.modifiers = chartdiffs.modifiers AND
				chartplays.rate = chartdiffs.rate AND
				chartplays.mode = chartdiffs.mode
			GROUP BY user_id
		) AS chartplays
		WHERE users.id == user_id
	]])
end

return UsersRepo
