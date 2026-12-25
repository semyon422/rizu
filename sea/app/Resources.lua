local class = require("class")

local IndexResource = require("sea.shared.http.IndexResource")
local StyleResource = require("sea.shared.http.StyleResource")
local DownloadResource = require("sea.shared.http.DownloadResource")
local PolicyResource = require("sea.shared.http.PolicyResource")
local WikiResource = require("sea.shared.http.WikiResource")
local DonateResource = require("sea.shared.http.DonateResource")
local DiscordResource = require("sea.shared.http.DiscordResource")

local AuthResource = require("sea.access.http.AuthResource")

local UsersResource = require("sea.access.http.UsersResource")
local UserApiResource = require("sea.access.http.UserApiResource")
local UserResource = require("sea.access.http.UserResource")
local AdminUsersResource = require("sea.access.http.AdminUsersResource")

local RankingsResource = require("sea.leaderboards.http.RankingsResource")

local LeaderboardsResource = require("sea.leaderboards.http.LeaderboardsResource")
local LeaderboardResource = require("sea.leaderboards.http.LeaderboardResource")

local DifftablesResource = require("sea.difftables.http.DifftablesResource")
local DifftableResource = require("sea.difftables.http.DifftableResource")

local ChartResource = require("sea.chart.http.ChartResource")
local ChartsResource = require("sea.chart.http.ChartsResource")
local ChartmetaResource = require("sea.chart.http.ChartmetaResource")
local ChartdiffResource = require("sea.chart.http.ChartdiffResource")
local ChartplayResource = require("sea.chart.http.ChartplayResource")

local WebsocketResource = require("sea.shared.http.WebsocketResource")

-- Bancho (osu! server) resources
local BanchoAdapter = require("bancho.adapter")
local BanchoServer = require("bancho.server.BanchoServer")
local BanchoProtocolResource = require("bancho.http.BanchoProtocolResource")
local OsuWebResource = require("bancho.http.OsuWebResource")
local BanchoFileResource = require("bancho.http.FileResource")
local BanchoAccountResource = require("bancho.http.AccountResource")

---@class sea.Resources
---@operator call: sea.Resources
local Resources = class()

---@param domain sea.Domain
---@param server_remote sea.ServerRemote
---@param views web.Views
---@param sessions web.Sessions
---@param app_config sea.AppConfig
---@param package_config {repo_url: string, servers: sphere.ServerConfig[]}
---@param bancho_config bancho.config.BanchoConfig
---@param shared_memory? web.SharedMemory Shared memory for cross-worker persistence
function Resources:new(domain, server_remote, views, sessions, app_config, package_config, bancho_config, shared_memory)
	self.index = IndexResource(views)
	self.style = StyleResource()
	self.download = DownloadResource(views, package_config.repo_url)
	self.policy = PolicyResource(views, app_config.responsible_person)
	self.wiki = WikiResource(views)
	self.donate = DonateResource(views)
	self.discord = DiscordResource()

	self.users = UsersResource(domain.users, views)
	self.user_api = UserApiResource(domain.users, domain.leaderboards, domain.user_activity_graph, domain.user_connections, domain.user_badges, domain.dans)

	self.rankings = RankingsResource(domain.users, domain.leaderboards, views, domain.user_connections)

	self.leaderboards = LeaderboardsResource(domain.leaderboards, views)
	self.leaderboard = LeaderboardResource(domain.leaderboards, domain.difftables, views)

	-- Teams are removed: templates and http resources in sea.teams.http were
	-- deleted, only the sea.teams domain stays. Rebuilding the http layer is
	-- required to bring teams back.

	self.difftables = DifftablesResource(domain.difftables, views)
	self.difftable = DifftableResource(domain.difftables, views)

	self.chart = ChartResource(views)
	self.charts = ChartsResource(nil, views)
	self.chartmeta = ChartmetaResource(nil, views)
	self.chartdiff = ChartdiffResource(nil, views)
	self.chartplay = ChartplayResource(nil, views)

	self.websocket = WebsocketResource(domain, views)

	self.bancho = BanchoServer(bancho_config, shared_memory)
	BanchoAdapter.setupSeaRepos(
		self.bancho,
		domain.users_repo,
		domain.repos.leaderboards_repo,
		domain.repos.charts_repo,
		domain.repos.osu_repo,
		domain.osu_beatmaps,
		domain.charts_storage,
		domain.chartplay_submission,
		domain.replays_storage
	)

	-- Bancho HTTP resources (domain-restricted)
	self.bancho_protocol = BanchoProtocolResource(self.bancho)
	self.bancho_web = OsuWebResource(self.bancho)
	self.bancho_files = BanchoFileResource(self.bancho)
	self.bancho_account = BanchoAccountResource(self.bancho)
	self.admin_users = AdminUsersResource(domain.users, views, sessions, self.bancho)
	self.auth = AuthResource(sessions, domain.users, views, self.bancho)
	self.user = UserResource(domain.users, domain.user_roles, domain.user_badges, domain.leaderboards, domain.dans, domain.user_activity_graph, views, domain.user_connections, sessions, self.bancho)
end

function Resources:getList()
	return {
		self.index,
		self.style,
		self.download,
		self.policy,
		self.wiki,
		self.donate,
		self.discord,

		self.auth,

		self.users,
		self.admin_users,
		self.user,
		self.user_api,

		self.rankings,

		self.leaderboards,
		self.leaderboard,

		self.difftables,
		self.difftable,

		self.chart,
		self.charts,
		self.chartmeta,
		self.chartdiff,
		self.chartplay,

		self.websocket,

		-- Bancho resources (domain-restricted to osu.*, c.*, etc.)
		self.bancho_protocol,
		self.bancho_web,
		self.bancho_files,
		self.bancho_account,
	}
end

return Resources
