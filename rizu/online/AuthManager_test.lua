local AuthManager = require("rizu.online.AuthManager")

local test = {}

local function makeManager()
	---@type string?
	local closed_with
	---@type string?
	local written
	local users = {}
	local auth_events = {}
	local cleared = false
	local sea_client = {
		client = {
			setUser = function(_, user)
				if user then table.insert(users, user) else cleared = true end
			end,
			loginStarted = function() table.insert(auth_events, {type = "login_started"}) end,
			loginSucceeded = function(_, user) table.insert(auth_events, {type = "login_succeeded", user = user}) end,
			loginFailed = function(_, err) table.insert(auth_events, {type = "login_failed", error = err}) end,
			authenticationResolved = function() table.insert(auth_events, {type = "authentication_resolved"}) end,
		},
		remote = {},
		closeWebsocket = function(_, err) closed_with = err end,
	}
	local config_model = {
		configs = {
			online = {url = "ws://test", tokens = {}, user = {}},
			urls = {servers = {{name = "Test", url = "ws://test"}}},
		},
		write = function(_, name) written = name end,
	}
	local manager = AuthManager(sea_client, config_model) ---@diagnostic disable-line
	return manager, sea_client, config_model, function() return closed_with, users, written, auth_events, cleared end
end

---@param t testing.T
function test.check_user_refreshes_user(t)
	local manager, sea_client, config_model, getValues = makeManager()
	local calls = {}
	sea_client.remote = {
		getUser = function()
			table.insert(calls, "getUser")
			return {id = 7, name = "player"}
		end,
		printAll = function() table.insert(calls, "printAll") end,
	}

	manager:checkUserAsync()
	local _, users = getValues()
	t:tdeq(calls, {"getUser", "printAll"})
	t:eq(users[1].id, 7)
	t:eq(config_model.configs.online.user.id, 7)
end

---@param t testing.T
function test.login_persists_server_token(t)
	local manager, sea_client, config_model, getValues = makeManager()
	sea_client.remote = {
		auth = {
			login = function()
				return {session = {id = 1}, user = {id = 2}, token = "token"}
			end,
			loginByToken = function() return true end,
		},
		getSession = function() return {id = 1} end,
		getUser = function() return {id = 2, name = "player"} end,
		printAll = function() end,
	}

	manager:loginAsync("user@example.com", "password")
	local _, users, written, auth_events = getValues()
	t:eq(config_model.configs.online.tokens["ws://test"], "token")
	t:eq(written, "online")
	t:eq(users[1].id, 2)
	t:eq(auth_events[1].type, "login_started")
	t:eq(auth_events[2].type, "login_succeeded")
	t:eq(auth_events[2].user.id, 2)
end

---@param t testing.T
function test.login_failure_emits_error(t)
	local manager, sea_client, _, getValues = makeManager()
	sea_client.remote = {auth = {login = function() return nil, "Invalid credentials" end}}

	manager:loginAsync("user@example.com", "bad password")
	local _, _, _, auth_events = getValues()
	t:tdeq(auth_events, {
		{type = "login_started"},
		{type = "login_failed", error = "Invalid credentials"},
	})
end

---@param t testing.T
function test.background_timeout_disconnects_without_throwing(t)
	local manager, sea_client, _, getValues = makeManager()
	sea_client.remote = {
		getUser = function() error("timeout") end,
	}

	local ok, co = pcall(manager.checkUser, manager)
	t:eq(ok, true)
	t:eq(coroutine.status(co), "dead")
	local closed_with = getValues()
	t:eq(closed_with, "user refresh failed")
end

---@param t testing.T
function test.rejected_saved_token_is_removed(t)
	local manager, sea_client, config_model, getValues = makeManager()
	local online = config_model.configs.online
	online.tokens["ws://test"] = "revoked-token"
	online.tokens["ws://other"] = "other-token"
	online.session = {id = 1}
	online.user = {id = 7}
	sea_client.remote = {auth = {loginByToken = function(_, token)
		t:eq(token, "revoked-token")
		return nil, "invalid session"
	end}}
	manager:checkSessionAsync()
	local _, _, written, events, cleared = getValues()
	t:assert(cleared)
	t:eq(online.tokens["ws://test"], nil)
	t:eq(online.tokens["ws://other"], "other-token")
	t:tdeq(online.session, {})
	t:tdeq(online.user, {})
	t:eq(written, "online")
	t:tdeq(events, {{type = "authentication_resolved"}})
end

---@param t testing.T
function test.transport_failure_preserves_saved_token(t)
	local manager, sea_client, config_model, getValues = makeManager()
	config_model.configs.online.tokens["ws://test"] = "still-valid-token"
	sea_client.remote = {auth = {loginByToken = function() error("timeout") end}}
	manager.checkSession(manager)
	local closed_with, _, written = getValues()
	t:eq(closed_with, "session check failed")
	t:eq(written, nil)
	t:eq(config_model.configs.online.tokens["ws://test"], "still-valid-token")
end

---@param t testing.T
function test.stale_rejection_does_not_clear_new_login(t)
	local manager, sea_client, config_model, getValues = makeManager()
	local online = config_model.configs.online
	online.tokens["ws://test"] = "old-token"
	online.session = {id = 1}
	online.user = {id = 7}
	sea_client.remote = {auth = {loginByToken = function()
		-- Simulate a fresh login winning while the old RPC was in flight.
		online.tokens["ws://test"] = "new-token"
		online.session = {id = 2}
		return nil, "invalid session"
	end}}
	manager:checkSessionAsync()
	local _, _, written, events = getValues()
	t:eq(online.tokens["ws://test"], "new-token")
	t:eq(online.session.id, 2)
	t:eq(online.user.id, 7)
	t:eq(written, nil)
	t:tdeq(events, {})
end

return test
