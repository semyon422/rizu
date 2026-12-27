local Online = require("rizu.api.Online")
local Play = require("rizu.api.Play")
local Result = require("rizu.api.Result")
local Gameplay = require("rizu.api.Gameplay")
local Input = require("rizu.api.Input")
local Skins = require("rizu.api.Skins")
local OnlineWrapper = require("rizu.online.OnlineWrapper")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local OnlineClient = require("rizu.online.OnlineClient")
local MultiplayerClient = require("sea.multi.MultiplayerClient")
local ChatClient = require("sea.chat.ChatClient")
local TimeRateModel = require("sphere.models.TimeRateModel")
local ModifierCoordinator = require("rizu.select.ModifierCoordinator")
local ModifierSelectModel = require("sphere.models.ModifierSelectModel")
local GameApi = require("rizu.api.GameApi")
local ScoringSettings = require("rizu.gamemodes.mania.ScoringSettings")
local ReplayBaseConfigurator = require("rizu.gameplay.ReplayBaseConfigurator")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

---@param t testing.T
function test.online_leaderboard_stats(t)
	local client = OnlineClient()
	local boards = {{id = 7, name = "4K", mode = "mania", rating_calc = "rizu"}}
	local pending = {}
	local wrapper = OnlineWrapper(client, {leaderboards = {
		getLeaderboards = function() return boards end,
		getUserLeaderboardUsers = function()
			pending[#pending + 1] = coroutine.running()
			return coroutine.yield()
		end,
	}} --[[@as any]])
	local online = Online({
		online_client = client, multiplayer_client = MultiplayerClient(), chat_client = ChatClient(), onlineModel = {},
	} --[[@as any]])
	local changes, failure = 0, nil
	online:on("leaderboards_changed", function(err)
		changes = changes + 1
		failure = err
	end)
	client:setConnected(true)
	wrapper:updateLeaderboards()
	t:tdeq(online:getLeaderboards(), boards)
	t:eq(changes, 1)
	t:eq(#pending, 0)
	client:setUser({id = 12} --[[@as any]])
	local entries = {{
		user_id = 12, leaderboard_id = 7, rank = 5, total_rating = 30, total_accuracy = 0.015,
		total_plays = 70, play_time = 8000, rating_speed = 31, rating_stamina = 29,
		rating_jacks = 27, rating_technical = 33,
	}}
	t:eq(online:getLeaderboardStats(7), nil)
	assert(coroutine.resume(pending[1], entries))
	t:eq(changes, 2)
	t:tdeq(online:getLeaderboardStats(7), {
		leaderboard_id = 7, rank = 5, rating = 30, accuracy = LeaderboardUser.normalizeAccuracy(0.015),
		play_count = 70, play_time = 8000, skills = {speed = 31, stamina = 29, jacks = 27, technical = 33},
	})
	t:eq(online:getLeaderboardStats(8), nil)
	client:chartplaySubmissionCompleted(42)
	client:setUser({id = 13} --[[@as any]])
	t:eq(online:getLeaderboardStats(7), nil)
	assert(coroutine.resume(pending[3], {{user_id = 13, leaderboard_id = 7, total_rating = 10, total_accuracy = 0.02}}))
	assert(coroutine.resume(pending[2], entries))
	t:eq(assert(online:getLeaderboardStats(7)).rating, 10, "ignore a previous account's late reply")
	t:eq(assert(online:getLeaderboardStats(7)).skills, nil)
	client:chartplaySubmissionCompleted(43)
	assert(coroutine.resume(pending[4], nil, "unavailable"))
	t:eq(failure, "unavailable")
	t:eq(assert(online:getLeaderboardStats(7)).rating, 10)
	client:setConnected(false)
	t:tdeq(online:getLeaderboards(), {})
	t:eq(online:getLeaderboardStats(7), nil)
end

---@param t testing.T
function test.online(t)
	local client = OnlineClient()
	local multiplayer = MultiplayerClient()
	local logins = {}
	local game = {
		online_client = client,
		multiplayer_client = multiplayer,
		chat_client = ChatClient(),
		avatar_cache = {get = function(_, url) return url and "image of " .. url end},
		onlineModel = {authManager = {
			login = function(_, email, password) logins[#logins + 1] = email .. ":" .. password end,
			logout = function() logins[#logins + 1] = "logout" end,
		}},
	}
	local online = Online(game --[[@as any]])
	local account, count = 0, 0
	online:on("account_changed", function() account = account + 1 end)
	online:on("online_count_changed", function() count = count + 1 end)

	t:eq(online:getUsername(), nil)
	t:eq(online:getOnlineCount(), nil)

	client:setUser({name = "Nimue", avatar = "a.png"} --[[@as any]])
	t:eq(account, 1)
	t:eq(online:getUsername(), nil, "a name is shown only while connected")
	client:setConnected(true)
	client:setOnlineCount(7)
	t:eq(account, 2)
	t:eq(count, 1)
	t:eq(online:getUsername(), "Nimue")
	t:eq(online:getAvatarUrl(), "a.png")
	t:eq(online:getOnlineCount(), 7)
	t:eq(online:getAvatar("a.png"), "image of a.png")

	local players = 0
	online:on("online_players_changed", function() players = players + 1 end)
	local now = os.time()
	multiplayer:setUsers({
		{name = "Nimue", avatar = "n.png", chartplays_count = 12, play_time = 3600, user_roles = {
			{role = "donator", started_at = 0, total_time = 0},
			{role = "owner", started_at = 0, total_time = 0},
		}},
		{name = "Aqua", avatar = "", chartplays_count = 0, play_time = 0, user_roles = {
			{role = "admin", started_at = 0, expires_at = now - 1, total_time = 0},
			{role = "donator", started_at = 0, expires_at = now + 3600, total_time = 0},
		}},
		{name = "Bob", avatar = "", chartplays_count = 1, play_time = 60, user_roles = {{role = "moderator"}}},
	} --[[@as any]])
	t:eq(players, 1)
	t:tdeq(online:getOnlinePlayers(), {
		{name = "Bob", avatar_url = "", chartplays_count = 1, play_time = 60},
		{name = "Aqua", avatar_url = "", role = "donator", chartplays_count = 0, play_time = 0},
		{name = "Nimue", avatar_url = "n.png", role = "admin", chartplays_count = 12, play_time = 3600},
	}, "an owner shows as admin, an expired role is ignored, the newest account counts as the latest")

	local joined = {} ---@type string[]
	online:on("player_joined", function(player) joined[#joined + 1] = player.name end)
	local users = multiplayer.users
	multiplayer:setUsers({users[1], {name = "Cara"}, users[2], users[3]} --[[@as any]])
	t:tdeq(joined, {"Cara"}, "the first list after connecting joins nobody")
	t:eq(online:getOnlinePlayers()[1].name, "Cara", "the latest to come online first")
	multiplayer:setUsers({users[2], {name = "Cara"}} --[[@as any]])
	multiplayer:setUsers({users[2], {name = "Cara"}, users[3]} --[[@as any]])
	t:tdeq(joined, {"Cara", "Bob"}, "leaving and coming back joins again")
	t:eq(online:getOnlinePlayers()[1].name, "Bob")
	multiplayer:setUsers({users[1], users[2], {name = "Cara"}, users[3]} --[[@as any]])
	t:tdeq(joined, {"Cara", "Bob"}, "this player does not join themselves")

	client:setConnected(false)
	t:tdeq(online:getOnlinePlayers(), {}, "no list while offline")
	client:setConnected(true)
	multiplayer:setUsers(users)
	t:tdeq(joined, {"Cara", "Bob"}, "the first list after a reconnect joins nobody")

	local scores = 0
	online:on("recent_scores_changed", function() scores = scores + 1 end)
	client:setRecentScores({{user_name = "Aqua", title = "Song", chart_name = "4K Hard", accuracy = 0.97}})
	t:eq(scores, 1)
	t:tdeq(online:getRecentScores(), {{player_name = "Aqua", title = "Song", difficulty = "4K Hard", accuracy = 0.97}})
	client:setConnected(false)
	t:tdeq(online:getRecentScores(), {}, "no scores while offline")
	client:setConnected(true)

	local results = {}
	online:login("a@b", "pw", function(ok, err) results[#results + 1] = {ok, err} end)
	online:login("c@d", "pw", function(ok, err) results[#results + 1] = {ok, err} end)
	client:loginFailed("wrong password")
	t:tdeq(results, {{false, "wrong password"}, {false, "wrong password"}})
	client:loginSucceeded({} --[[@as any]])
	t:eq(#results, 2, "a login that has ended does not hear the next one")
	online:logout()
	t:tdeq(logins, {"a@b:pw", "c@d:pw", "logout"})
end

---@param t testing.T
function test.online_chat_send(t)
	local chat = ChatClient()
	local game = {
		online_client = OnlineClient(),
		multiplayer_client = MultiplayerClient(),
		chat_client = chat,
		onlineModel = {authManager = {}},
	}
	local online = Online(game --[[@as any]])
	local results = {}
	local function record(ok, err) results[#results + 1] = {ok, err} end

	chat.server_remote = {chat = {sendMessage = function() error("aqua/coext.lua:66: [client] not connected", 0) end}} --[[@as any]]
	online:sendChatMessage("hi", record)
	chat.server_remote = {chat = {sendMessage = function() return nil, "not logged in" end}} --[[@as any]]
	online:sendChatMessage("hi", record)
	chat.server_remote = {chat = {sendMessage = function() return true end}} --[[@as any]]
	online:sendChatMessage("hi", record)

	t:tdeq(results, {{false, "[client] not connected"}, {false, "not logged in"}, {true}})
end

---@param t testing.T
function test.version(t)
	t:eq(type(GameApi.version), "number")
end

---@return rizu.api.Play play
---@return table game
---@return fun(): integer changes How many times the game was told the mods changed.
local function createPlay()
	local settings = Settings.createConfig(FakeFilesystem())
	local configurator = ReplayBaseConfigurator(settings)
	local select_model = ModifierSelectModel(configurator)
	local changed = 0
	local change = select_model.change
	select_model.change = function(self) changed = changed + 1; change(self) end
	local time_rate_model = TimeRateModel(configurator)
	-- The backend, not the API, tells the select model about a new rate.
	time_rate_model:onChanged(function() select_model:change() end)
	local game = {
		replayBaseConfigurator = configurator,
		timeRateModel = time_rate_model,
		modifierSelectModel = select_model,
		gameplayInteractor = {replay_stores = {}},
		chartSelector = {},
		settings = settings,
	}
	game.modifierCoordinator = ModifierCoordinator(game.chartSelector, {}, select_model, {}, {}, time_rate_model, {})
	return Play(game --[[@as any]]), game, function() return changed end
end

---@param t testing.T
function test.copy_score_settings(t)
	local play, game = createPlay()
	game.chartSelector.chartview = {inputmode = "4key"}
	game.modifierCoordinator.state = ModifierCoordinator.getModifierMeta("4key", {})
	local score = require("sea.chart.Chartplay")()
	score.rate, score.rate_type = 2, "exp"
	score.const, score.tap_only, score.custom = true, true, true
	score.columns_order = {2, 1, 4, 3}
	score.timings = require("sea.chart.Timings")("osuod", 7.5)
	score.subtimings = require("sea.chart.Subtimings")("scorev", 2)
	score.healths = require("sea.chart.Healths")("simple", 65)
	score.modifiers = {{id = 9, version = 1}}
	local row = score --[[@as rizu.api.Score]]
	play:setToggle("mirror_all", true)
	t:assert(play:copyColumnOrder(row))
	t:tdeq(game.replayBaseConfigurator:createReplayBase("4key").columns_order, score.columns_order)
	t:eq(play:getRate(), 1)
	t:eq(play:getModCount(), 0)
	t:eq(play:getMutatorCount(), 0)
	play:setToggle("random_columns", true)
	t:assert(play:copyReplayBase(row))
	t:eq(play:getRate(), 2)
	t:eq(play:getRateType(), "exp")
	t:eq(play:getModCount(), 2)
	t:eq(play:canAddMutator("NoLongNote"), false)
	t:eq(play:getTimingValue(), 7.5)
	t:eq(play:getOsuScoreVersion(), 2)
	t:eq(play:getOsuHp(), 6.5)
	t:eq(play:getToggle("random_columns"), false)
	t:eq(game.replayBaseConfigurator.custom, true)
	play:removeMutator(1)
	t:eq(#score.modifiers, 1)
	score.columns_order = {1, 2}
	t:eq(play:copyColumnOrder(row), false)
	t:tdeq(play:getColumnOrder(), {2, 1, 4, 3})
	score.columns_order = nil
	t:assert(play:copyColumnOrder(row))
	t:tdeq(play:getColumnOrder(), {1, 2, 3, 4})
end

---@param t testing.T
function test.copy_replay_base_validates_before_changing_settings(t)
	local play, game = createPlay()
	game.chartSelector.chartview = {inputmode = "4key"}
	local score = require("sea.chart.Chartplay")()
	score.rate = 1.5
	score.timings = require("sea.chart.Timings")("osuod", 7)
	score.subtimings = require("sea.chart.Subtimings").decode(1103)
	local row = score --[[@as rizu.api.Score]]
	play:setToggle("mirror_all", true)
	local events = {}
	play:on("rate_changed", function() table.insert(events, "rate") end)
	play:on("mods_changed", function() table.insert(events, "mods") end)
	t:tdeq({play:copyReplayBase(row)}, {false, "Unsupported score subtimings"})
	score.subtimings = nil
	score.columns_order = {2, 1}
	t:eq(play:copyReplayBase(row), false)
	t:tdeq(events, {})
	t:eq(play:getRate(), 1)
	t:eq(play:getToggle("mirror_all"), true)
	t:eq(play:getToggle("auto_timings"), true)

	-- Automap changes the number of columns before the recorded order applies.
	score.modifiers = {{id = 11, version = 1, value = 2}}
	t:assert(play:copyReplayBase(row))
	t:tdeq(events, {"rate", "mods"})
	t:eq(play:getMutatorPosition(), 2)
	t:eq(play:getRate(), 1.5)
	t:tdeq(play:getColumnOrder(), {2, 1})
end

---@param t testing.T
function test.play_rate(t)
	local play, _, changes = createPlay()
	local events = 0
	play:on("rate_changed", function() events = events + 1 end)

	play:changeRate(2)
	t:eq(events, 1)
	t:eq(changes(), 1)
	t:assert(math.abs(play:getRate() - 1.1) < 1e-6)
	t:eq(play:getModCount(), 0)
	t:eq(play:getMutatorCount(), 0)

	play:setRateType("exp")
	t:eq(play:getRateType(), "exp")
	t:tdeq({play:getRateValue()}, {1, -20, 20, 1})
	play:setRateValue(0)
	t:eq(play:getRate(), 1)
	t:eq(events, 3)
end

---@param t testing.T
function test.play_mods_and_judging(t)
	local play, game, changes = createPlay()
	local events = 0
	play:on("mods_changed", function() events = events + 1 end)

	play:setToggle("constant_scroll", true)
	play:setToggle("taps_only", true)
	t:eq(play:getToggle("constant_scroll"), true)
	t:eq(game.replayBaseConfigurator.const, true)
	t:eq(play:getModCount(), 2)
	t:eq(events, 2)
	t:eq(changes(), 2)

	t:eq(play:getToggle("auto_timings"), true)
	play:setToggle("auto_timings", false)
	t:eq(play:getToggle("auto_timings"), false)
	t:eq(play:getTimingSystem(), "osuod")
	t:eq(play:getTimingValue(), 8)

	play:setTimingValue(9.7)
	t:eq(play:getOsuScoreVersion(), 1)
	play:setOsuScoreVersion(2)
	t:eq(play:getOsuScoreVersion(), 2)

	play:setTimingSystem("etternaj")
	play:setTimingValue(7)
	play:setTimingSystem("osuod")
	t:eq(play:getTimingValue(), 9.7, "a system comes back with its last value")
	play:setTimingSystem("quaver")
	t:eq(play:getTimingValue(), 0)
	t:eq(events, 9)

	-- Accuracy and gauge are picked apart from the hit windows.
	play:setToggle("auto_accuracy", false)
	play:setAccuracySystem("etternaj")
	play:setAccuracyValue(6)
	t:eq(play:getTimingSystem(), "quaver")
	t:eq(play:getAccuracyValue(), 6)
	t:eq(play:getAccuracyOsuScoreVersion(), 1)
	t:eq(assert(ScoringSettings.getPickedAccuracy(game.settings)):getName(), "Etterna J6")

	play:setToggle("auto_healths", false)
	t:eq(play:getGauge(), "simple")
	play:setGauge("lr2")
	play:setLr2Gauge(2)
	t:eq(ScoringSettings.getPickedHealths(game.settings), require("sea.chart.Healths")("lr2", 2))

	play:setToggle("random_columns", true)
	t:eq(play:getToggle("random_columns"), true)
	t:eq(play:getModCount(), 2, "random columns does not count as a mod")
end

---@param t testing.T
function test.play_mutators(t)
	local play, game, changes = createPlay()
	local events = 0
	play:on("mods_changed", function() events = events + 1 end)

	t:assert(#play:getAvailableMutators() > 0)
	play:addMutator("Mirror")
	play:addMutator("Shift")
	t:eq(play:getMutatorCount(), 2)
	t:eq(play:getMutatorName(play:getMutators()[2]), "Shift")
	t:eq(play:getMutatorPosition(), 3)
	t:eq(events, 2)
	t:assert(changes() >= 2, "the select model is told")

	play:setMutatorPosition(1)
	play:addMutator("BracketSwap")
	t:eq(play:getMutatorName(play:getMutators()[1]), "BracketSwap")
	play:setMutatorPosition(99)
	t:eq(play:getMutatorPosition(), 4, "the insertion point stays in the list")

	t:eq(play:hasMutatorValue(play:getMutators()[1]), false)
	local shift = play:getMutators()[3]
	t:eq(play:hasMutatorValue(shift), true)
	local before = shift.value
	t:eq(play:changeMutatorValue(3, 1), true)
	t:assert(shift.value ~= before)
	t:eq(play:changeMutatorValue(1, 1), false, "a mutator without a setting has nothing to change")

	play:addMutator("NoLongNote")
	t:eq(play:canAddMutator("NoLongNote"), false)
	local count = play:getMutatorCount()
	play:addMutator("NoLongNote")
	t:eq(play:getMutatorCount(), count, "a mutator that can be used once is not added twice")

	play:removeMutator(1)
	t:eq(play:getMutatorCount(), count - 1)
	t:eq(#game.replayBaseConfigurator.modifiers, count - 1)
end

---@param t testing.T
function test.play_start(t)
	local play, game = createPlay()
	local interactor = game.gameplayInteractor ---@type table
	game.gameInteractor = {loadGameplaySelectedChartAsync = function() return interactor.autoplay end}
	interactor.loadLocalReplay = function(_, hash, index, mode)
		if mode == "taiko" then t:tdeq({hash, index}, {"file", 1}) end
		return hash == "h" or hash == "file", "no replay"
	end
	game.chartSelector.chartview = {hash = "h", index = 1, chartmeta_mode = "mania"}

	local function start(options)
		local result
		play:start(options, function(ok, err) result = {ok, err} end)
		return result
	end

	-- Loading runs in a coroutine, which the test runner finishes before returning.
	t:tdeq(start({autoplay = true}), {true})
	t:eq(interactor.autoplay, true)
	t:eq(interactor.replaying, false)
	t:tdeq(start({}), {false})
	t:eq(interactor.autoplay, false)

	t:eq(play:hasLocalReplays(), false)
	t:tdeq(start({replay = true}), {false, "The selected chart has no local replay."})
	interactor.replay_stores.mania = {}
	t:eq(play:hasLocalReplays(), true)
	t:tdeq(start({replay = true}), {false})
	interactor.result = {mode = "taiko", hash = "file", index = 1}
	interactor.replay_stores.taiko = {}
	interactor.loadFileAsync = function(_, path) return path == "file.osu" end
	t:tdeq(start({path = "file.osu", replay = true}), {true})
end

---@param t testing.T
function test.result(t)
	local judges = {
		timings = {name = "etternaj", data = 4},
		getKey = function() return "etterna" end,
		getJudges = function() return {1, 0, 1} end,
	}
	local score_engine = {
		scores = {},
		sequence = {
			{base = {currentTime = 1, lastMean = 0.01, deltaTime = -0.02}, etterna = {last_judge = 1}},
			{base = {currentTime = 2, isMiss = true}, etterna = {last_judge = 3}},
		},
	}
	local game = {
		gameplayInteractor = {result = {mode = "mania", score_engine = score_engine, pause_count = 2, judges_count = 3}},
		computeContext = {chartdiff = {judges_count = 3}, chartplay = {rate = 1.5, pause_count = 0}},
		resultController = {},
		replayBaseConfigurator = {rate = 1.2, modifiers = {{id = 1}}},
	}
	local result = Result(game --[[@as any]])

	t:eq(Result({gameplayInteractor = {}} --[[@as any]]):hasScore(), false)
	t:eq(result:hasScore(), false)
	score_engine.judgesSource = judges
	score_engine.accuracySource = {}
	t:eq(result:hasScore(), true)

	t:tdeq(result:getHits(), {
		{time = 1, kind = "hit", delta = -0.02, judge = 1, accuracy = 0, mean = 0.01, normalscore = 0},
		{time = 2, kind = "miss", delta = 0, judge = 3, accuracy = 0, mean = 0, normalscore = 0},
	})
	local early, late = result:getHitWindow()
	t:assert(early < 0 and late > 0)
	t:tdeq({result:getMaxCombo()}, {0, 3})

	-- After a play the numbers are the player's own, for a replayed score they are the score's.
	t:tdeq({result:getRate(), result:getPauseCount(), #result:getMutators()}, {1.2, 2, 1})
	game.resultController.replay = {}
	game.resultController.replay_base = {modifiers = {}}
	t:tdeq({result:getRate(), result:getPauseCount(), #result:getMutators()}, {1.5, 0, 0})
end

---@param t testing.T
function test.gameplay_score(t)
	local preview = Gameplay({gameplayInteractor = {}} --[[@as any]])
	t:eq(preview:getJudgementCount(), 0)

	local sequence = {
		{base = {isMiss = false, isEarlyHit = false, deltaTime = -0.012}, osu = {visual_judge = 2}},
		{base = {isMiss = true, isEarlyHit = false, deltaTime = 0.2}},
	}
	local score_engine = {
		scores = {base = {hitCount = 1, missCount = 1}},
		sequence = sequence,
		judgesSource = {getKey = function() return "osu" end, getJudgeNames = function() return {"300", "200"} end},
	}
	local mania = Gameplay({gameplayInteractor = {rhythm_engine = setmetatable({score_engine = score_engine}, require("rizu.gamemodes.mania.Engine"))}} --[[@as any]])
	t:tdeq({mania:getHitCounts()}, {1, 1})
	t:eq(mania:getScore(), nil, "a missing source reads as nil")
	t:eq(mania:getJudgementCount(), 2)
	t:tdeq({mania:getJudgement(1)}, {"hit", -0.012, 2})
	t:tdeq({mania:getJudgement(2)}, {"miss", 0})
	t:tdeq(mania:getJudgeNames(), {"300", "200"})
	t:eq(mania:getJudgeWindows(), nil)

	local taiko = Gameplay({gameplayInteractor = {rhythm_engine = setmetatable({rules = {hits = 3, misses = 2}}, require("rizu.engine.RulesEngine"))}} --[[@as any]])
	t:tdeq({taiko:getHitCounts()}, {3, 2})
	t:eq(taiko:getJudgementCount(), 0)
	t:tdeq(taiko:getVisibleNotes(), {})
	t:eq(taiko:isColumnPressed(1), false)
end

---@param t testing.T
function test.gameplay_beat_phase(t)
	local function tempo(time, beat_duration)
		return {tempo = {point = {absoluteTime = time}, getBeatDuration = function() return beat_duration end}}
	end
	local time = 0.75
	local chart = {layers = {main = {getPointList = function() return {tempo(0, 0.5), tempo(1, 1)} end}}}
	local gameplay = Gameplay({gameplayInteractor = {rhythm_engine = {chart = chart, visual_info = {getTime = function() return time end}}}} --[[@as any]])
	t:eq(gameplay:getBeatPhase(), 0.5)
	time = 1.25
	t:eq(gameplay:getBeatPhase(), 0.25)
	local empty_chart = {layers = {main = {getPointList = function() return {} end}}}
	t:eq(Gameplay({gameplayInteractor = {rhythm_engine = {chart = empty_chart}}} --[[@as any]]):getBeatPhase(), nil)
end

---@param t testing.T
function test.input_bindings(t)
	local config, writes = {}, 0
	local game = {configModel = {configs = {input = config}, write = function() writes = writes + 1 end}}
	local input = Input(game --[[@as any]])
	local changes = {}
	input:on("bindings_changed", function(mode) changes[#changes + 1] = mode end)

	t:tdeq(input:getColumns("4key"), {"key1", "key2", "key3", "key4"})
	t:eq(input:getSlotCount("key1"), 1)
	t:eq(input:getSlotCount("scratch1"), 2)

	t:eq(input:getBinding("4key", "key2", 1), nil)
	input:setBinding("4key", "key2", 1, "d", "keyboard", 1)
	t:tdeq({input:getBinding("4key", "key2", 1)}, {"d", "keyboard", 1})
	t:eq(writes, 1)

	input:clearBinding("4key", "key2", 1)
	t:eq(input:getBinding("4key", "key2", 1), nil)
	input:setBinding("4key", "key1", 1, "a", "keyboard", 1)
	input:resetBindings("4key")
	t:eq(input:getBinding("4key", "key1", 1), nil)
	t:eq(writes, 4)
	t:tdeq(changes, {"4key", "4key", "4key", "4key"})
end

---@param t testing.T
function test.skins(t)
	local list = {{path = "builtin/mania"}, {path = "skins/a"}}
	local registry_listener, selected
	local game = {
		skinRegistry = {
			onChanged = function(_, f) registry_listener = f end,
			getSkinsFor = function() return list end,
			resolve = function() return list[2] end,
			select = function(_, gamemode, mode, skin) selected = {gamemode, mode, skin} end,
		},
		chartSelector = {chartview = {chartmeta_mode = "mania"}, isPlayableChartview = function() return true end},
		modifierCoordinator = {state = {inputMode = "7key"}},
	}
	local skins = Skins(game --[[@as any]])
	local changed = 0
	skins:on("skins_changed", function() changed = changed + 1 end)

	t:tdeq({skins:getContext()}, {"mania", "7key"})
	t:eq(skins:getList("mania", "7key"), list)
	t:eq(skins:getSelected("mania", "7key"), list[2])
	skins:select("mania", "7key", list[1])
	t:tdeq(selected, {"mania", "7key", list[1]})
	registry_listener()
	t:eq(changed, 1)

	game.chartSelector.isPlayableChartview = function() return false end
	t:eq(skins:getContext(), nil)
end

return test
