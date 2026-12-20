local class = require("class")
local icc_co = require("icc.co")

---@class rizu.OnlineWrapper
---@operator call: rizu.OnlineWrapper
local OnlineWrapper = class()

---@param client rizu.OnlineClient
---@param server_remote sea.ServerRemote
function OnlineWrapper:new(client, server_remote)
	self.client = client
	self.server_remote = server_remote

	local request = 0
	client:onChanged(function(event)
		if event.type ~= "user_changed" and event.type ~= "chartplay_submitted" then return end
		request = request + 1
		local current = request
		local user = client:getUser()
		if not (client:isConnected() and user and user.id) then return end

		icc_co.pwrap(function()
			return server_remote.leaderboards:getUserLeaderboardUsers()
		end, function(ok, entries, err)
			if current ~= request or not client:isConnected() then return end
			if not ok or not entries then
				client:setLeaderboardUsers(nil, tostring(err or entries or "Failed to load leaderboard stats"))
				return
			end
			client:setLeaderboardUsers(entries)
		end)()
	end)
end

function OnlineWrapper:updateLeaderboards()
	self.client:setLeaderboards(self.server_remote.leaderboards:getLeaderboards() or {})
end

return OnlineWrapper
