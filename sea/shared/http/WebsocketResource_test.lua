local TestNats = require("icc.nats.TestNats")

local test = {}

---@param t testing.T
---@param failure "connect"|"loop"|nil
---@param active boolean?
local function check_cleanup(t, failure, active)
	local user = require("sea.access.User")()
	local session = require("sea.access.Session")()
	if active ~= nil then
		user.id = 42
		session.id, session.user_id, session.active = 9, user.id, true
	end
	local checked, dispatched, closed = 0, 0, 0
	local nc = TestNats()
	local disconnected = 0
	local fake_ws = {
		protocol = {},
		handshake = function() return true end,
		send_close = function(_, code)
			t:eq(code, 1008)
			closed = closed + 1
		end,
		loop = function(self)
			if failure == "loop" then error("receive failed") end
			local msg = require("icc.Message")()
			self.protocol:text(require("icc.StringBufferPeer"):encode(msg), true)
			return true
		end,
	}
	local fake_connections = {
		task_handler = {handle = function() dispatched = dispatched + 1 end},
		getNats = function() return nc end,
		createClientTaskHandler = function() return {} end,
	}
	local fake_domain = {
		user_connections = fake_connections,
		users = {checkSession = function(_, value)
			t:eq(value, session)
			checked = checked + 1
			if active then return session end
		end},
		onConnect = function()
			t:eq(#nc.subscribers, 3)
			if failure == "connect" then error("connect failed") end
		end,
		onDisconnect = function()
			t:eq(#nc.subscribers, 0)
			disconnected = disconnected + 1
		end,
	}
	-- Isolate lifecycle failures from the real socket parser and domain/database.
	local path = debug.getinfo(1, "S").source:sub(2):gsub("WebsocketResource_test.lua$", "WebsocketResource.lua")
	local loader = assert(loadfile(path))
	setfenv(loader, setmetatable({require = function(name)
		if name == "web.ws.Websocket" then return function() return fake_ws end end
		return require(name)
	end}, {__index = _G}))
	local Resource = loader()
	local resource = Resource(fake_domain, {})
	local ok, err = pcall(resource.server, resource, {}, {}, {
		session_user = user, session = session, peer_id = "test:123", ip = "test", port = 123,
	})
	t:eq(ok, failure == nil)
	if failure then t:assert(tostring(err):find(failure == "loop" and "receive failed" or "connect failed", 1, true)) end
	if not failure then
		t:eq(checked, active == nil and 0 or 1)
		t:eq(dispatched, active == false and 0 or 1)
		t:eq(closed, active == false and 1 or 0)
	end
	t:eq(disconnected, 1)
	t:eq(#nc.subscribers, 0)
end

---@param t testing.T
function test.normal_disconnect(t)
	check_cleanup(t)
end

---@param t testing.T
function test.failed_on_connect(t)
	check_cleanup(t, "connect")
end

---@param t testing.T
function test.failed_receive_loop(t)
	check_cleanup(t, "loop")
end

---@param t testing.T
function test.active_session_can_dispatch(t)
	check_cleanup(t, nil, true)
end

---@param t testing.T
function test.revoked_session_cannot_dispatch(t)
	check_cleanup(t, nil, false)
end

return test
