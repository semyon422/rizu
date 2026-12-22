local User = require("sea.access.User")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local OnlineClient = require("rizu.online.OnlineClient")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

---@param t testing.T
function test.session_presence(t)
	local rpc = package.loaded.discordRPC
	package.loaded.discordRPC = {initialize = function() end}
	---@type rizu.DiscordModel
	local DiscordModel = dofile("rizu/app/DiscordModel.lua")
	package.loaded.discordRPC = rpc

	local model = DiscordModel(Settings.createConfig(FakeFilesystem()))
	model:load()
	model.session_start = 123
	local client = OnlineClient()
	t:tdeq(model:getPresence(client), {startTimestamp = 123, details = "In menus"})

	client:setConnected(true)
	local user = User()
	user.id, user.name = 7, "Player"
	client:setUser(user)
	local board = Leaderboard()
	board.id, board.rating_calc = 1, "rizu"
	client:setLeaderboards({board})
	t:tdeq(model:getPresence(client), {startTimestamp = 123, details = "Player"})

	model:setPresence({details = "Song", state = "Playing"})
	local entry = LeaderboardUser()
	entry.leaderboard_id, entry.user_id, entry.total_rating = board.id, user.id, 31.7
	client:setLeaderboardUsers({entry})
	t:tdeq(model:getPresence(client), {startTimestamp = 123, details = "Song", state = "Playing"})
	model:setPresence({})
	t:tdeq(model:getPresence(client), {startTimestamp = 123, details = "Player", state = "Rizu rating: 31.70"})
	client:setUser(nil)
	t:tdeq(model:getPresence(client), {startTimestamp = 123, details = "In menus"})
end

return test
