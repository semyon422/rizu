local ReplayBase = require("sea.replays.ReplayBase")
local InputMode = require("chart.core.InputMode")
local GameplayInteractor = require("rizu.gameplay.GameplayInteractor")
local GameplaySession = require("rizu.gameplay.GameplaySession")
local RhythmEngine = require("rizu.gamemodes.mania.Engine")
local ManiaInput = require("rizu.gamemodes.mania.Input")
local Gamemodes = require("rizu.gameplay.Gamemodes")
local TestChartFactory = require("sea.chart.TestChartFactory")
local TimingValues = require("sea.chart.TimingValues")
local PauseModel = require("sphere.models.PauseModel")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")

local test = {}

---@param t testing.T
function test.uses_computed_chart_input_mode(t)
	local chart = {inputMode = InputMode("10key")}
	t:eq(GameplayInteractor.getInputMode(chart), "10key")
end

---@param t testing.T
function test.selected_skin_directory_joins_resource_paths_by_priority(t)
	local osu_skin = {path = "skins/osu", format = "osu"}
	local mania_skin = {path = "skins/mania", format = "lua"}
	local builtin_skin = {path = "builtin/mania", format = "builtin"}
	local top_priority = false
	local interactor = {
		game = {
			settings = {getBoolean = function() return top_priority end},
			skinRegistry = {
				resolve = function(_, gamemode, input_mode)
					if gamemode == "osu" then return osu_skin end
					return input_mode == "4key" and mania_skin or builtin_skin
				end,
			},
		},
		getSkinDirectory = GameplayInteractor.getSkinDirectory,
	}
	local chartview = {location_dir = "chart"}
	local aim = {name = "osu", resource_paths = {"userdata/hitsounds"}}
	local mania = {name = "mania", resource_paths = {"userdata/hitsounds"}}

	t:tdeq(GameplayInteractor.getResourcePaths(interactor, chartview, aim, "1osu"),
		{"chart", "skins/osu", "userdata/hitsounds"})
	t:tdeq(GameplayInteractor.getResourcePaths(interactor, chartview, mania, "4key"),
		{"chart", "skins/mania", "userdata/hitsounds"})
	t:tdeq(GameplayInteractor.getResourcePaths(interactor, chartview, mania, "7key"),
		{"chart", "userdata/hitsounds"})
	top_priority = true
	t:tdeq(GameplayInteractor.getResourcePaths(interactor, chartview, aim, "1osu"),
		{"skins/osu", "chart", "userdata/hitsounds"})
end

---@param t testing.T
function test.paused_input_updates_binding(t)
	local session = {receive = function() end}
	local input = ManiaInput({["4key"] = {{{"a", "keyboard", 1}}}}, "4key")
	local interactor = setmetatable({
		clock = {getTime = function() return 0 end}, game = {},
		gameplay_session = session,
		gamemode = Gamemodes.mania,
		input = input,
	}, {__index = GameplayInteractor})
	---@cast interactor rizu.GameplayInteractor
	t:has_not_error(function()
		interactor:receive({name = "inputchanged", "keyboard", 1, "a", true})
	end)
end

---@param t testing.T
function test.debounce_filters_press_release_pairs_per_key(t)
	local events = {}
	local interactor = setmetatable({
		clock = {getTime = function() return 1 end}, game = {},
		gameplay_session = {receive = function(_, event) table.insert(events, event) end},
		gamemode = Gamemodes.mania,
		input = ManiaInput({["4key"] = {
			{{"a", "keyboard", 1}},
			{{"s", "keyboard", 1}},
		}}, "4key"),
		input_debounce = 0.01,
		next_press = {},
		keys_down = {},
	}, {__index = GameplayInteractor})
	---@cast interactor rizu.GameplayInteractor

	local function tap(key, time)
		interactor:receive({name = "inputchanged", time = time, "keyboard", 1, key, true})
		interactor:receive({name = "inputchanged", time = time + 0.001, "keyboard", 1, key, false})
	end
	tap("a", 0)
	tap("a", 0.003)
	tap("s", 0.005)
	tap("a", 0.01)
	t:eq(#events, 6)
	t:eq(events[2].value, false)
	t:eq(events[3].column, 2)
	t:eq(events[5].column, 1)

	interactor.input_debounce = 0
	tap("a", 0.012)
	t:eq(#events, 8)
end

---@param t testing.T
function test.threaded_mania_resolves_keys_before_frame_deadlines(t)
	local re = RhythmEngine()
	local session = GameplaySession(re)
	local res = TestChartFactory():create("4key", {{time = 2, column = 1, end_time = 3}})
	re:setChart(res.chart, res.chartmeta, res.chartdiff)
	re:setTimingValues(TimingValues())
	re:load()
	re:setAudioEnabled(false)
	re:setPlayTime(0, 10)
	session:update(0)
	session:play()
	re:setTime(0)
	session:update(1.99)
	re.time_engine:setAdjustFunction(function() return 2.5 end)
	local interactor = setmetatable({
		loaded = true, threaded_input = true, gamemode = Gamemodes.mania,
		clock = {getTime = function() return 2.5 end},
		game = {pauseModel = {update = function() end}},
		gameplay_session = session,
		input = ManiaInput({["4key"] = {{{"a", "keyboard", 1}}}}, "4key"),
	}, {__index = GameplayInteractor})
	---@cast interactor rizu.GameplayInteractor
	interactor:update(0.51, false)
	interactor:receive({name = "inputchanged", time = 2, "keyboard", 1, "a", true})
	local frames = session.replay_recorder.frames
	t:assert(re.input_engine.event_catches[frames[1].event.id])
	interactor:receive({name = "inputchanged", time = 2.015625, "keyboard", 1, "a", false})
	interactor:update(0.51, true)
	t:eq(frames[1].time, 2)
	t:eq(frames[2].time, 2.015625)
	t:eq(re:getTime(), 2.5)
end

---@param t testing.T
function test.direct_engine_pause_preserves_long_note_and_binding(t)
	local re = RhythmEngine()
	local session = GameplaySession(re)
	local res = TestChartFactory():create("4key", {
		{time = 2, column = 1, end_time = 5},
		{time = 6, column = 1},
	})
	re:setChart(res.chart, res.chartmeta, res.chartdiff)
	re:setTimingValues(TimingValues())
	re:load()
	re:setAudioEnabled(false)
	re:setPlayTime(0, 10)
	session:update(0)
	session:play()
	re:setTime(0)
	session:update(2)
	local time = 2
	local interactor = setmetatable({
		clock = {getTime = function() return time end}, game = {},
		gameplay_session = session,
		gamemode = Gamemodes.mania,
		input = ManiaInput({["4key"] = {
			{{"a", "keyboard", 1}},
			{{"s", "keyboard", 1}},
		}}, "4key"),
	}, {__index = GameplayInteractor})
	---@cast interactor rizu.GameplayInteractor

	interactor:receive({name = "inputchanged", "keyboard", 1, "a", true})
	local id = session.replay_recorder.frames[1].event.id
	local note = re.input_engine.event_catches[id]
	t:assert(note)

	-- PauseModel pauses the engine directly, not the session.
	re:pause()
	t:eq(session:isPaused(), true)
	time = 3
	interactor:receive({name = "inputchanged", "keyboard", 1, "a", false})
	interactor:receive({name = "inputchanged", "keyboard", 1, "s", true})
	interactor:receive({name = "inputchanged", "keyboard", 1, "a", true})
	t:eq(#session.replay_recorder.frames, 4)
	id = session.replay_recorder.frames[4].event.id
	t:eq(re.input_engine.event_catches[id], note)
	t:eq(re:isColumnPressed(1), true)
	t:eq(re:isColumnPressed(2), true)

	session:update(time)
	re:play()
	t:eq(session:isPaused(), false)
	t:eq(re.input_engine.event_catches[id], note)
	time = 4
	session:update(time)
	interactor:receive({name = "inputchanged", "keyboard", 1, "a", false})
	t:eq(#session.replay_recorder.frames, 5)
	t:eq(session.replay_recorder.frames[5].event.id, id)
	t:eq(re.input_engine.event_catches[id], nil)
	t:eq(re:isColumnPressed(1), false)
end

---@param t testing.T
function test.retry_request_starts_one_fresh_attempt(t)
	for _, state in ipairs({"play", "pause"}) do
		local settings = Settings.createConfig(FakeFilesystem())
		settings:setNumber(Settings.keys.gameplay.time_play_retry, 0)
		settings:setNumber(Settings.keys.gameplay.time_pause_retry, 0)
		local pause_model = PauseModel(settings, {})
		pause_model:load()
		pause_model.state = state
		local attempts = 0
		local plays = 0
		local session = {update = function() end}
		local interactor = setmetatable({gamemode = Gamemodes.mania,
			loaded = true,
			autoplay = true,
			playfield = {
				unload = function() t:eq(attempts, 0) end,
				load = function() t:eq(attempts, 1); t:eq(plays, 0) end,
			},
			gameplay_session = session,
			rhythm_engine = {chartmeta = {}},
			clock = {getTime = function() return 10 end},
			game = {
				pauseModel = pause_model,
				discordModel = {setPresence = function(_, presence) t:eq(presence.state, "Autoplay") end},
				multiplayerModel = {client = {isInRoom = function() return false end}},
			},
			loadAttempt = function(self, autoplay)
				t:eq(autoplay, true)
				attempts = attempts + 1
				self.playfield:load()
				self.gameplay_session = {update = function() end, play = function()
					plays = plays + 1
				end}
			end,
		}, {__index = GameplayInteractor})
		---@cast interactor rizu.GameplayInteractor

		interactor:changePlayState("retry")
		t:eq(pause_model.needRetry, true)
		interactor:update(0.25)
		t:ne(interactor.gameplay_session, session)
		t:eq(attempts, 1)
		t:eq(plays, 1)
		t:eq(pause_model.needRetry, false)
		t:eq(pause_model.state, "play")
		interactor:update(0.25)
		t:eq(attempts, 1)
	end
end

---@param t testing.T
function test.taiko_deadlines_wait_for_queued_input_and_score_is_never_saved(t)
	local updates, saves = 0, 0
	local re = {mode = "taiko", getResult = function() return {} end, unload = function() end, setTime = function() end}
	local session = {
		rhythm_engine = re, play_type = "manual",
		update = function() updates = updates + 1 end,
		hasResult = function() return true end,
	}
	local interactor = setmetatable({
		loaded = true, load_generation = 0, gameplay_session = session, gamemode = Gamemodes.taiko,
		rhythm_engine = re,
		clock = {getTime = function() return 10 end},
		game = {
			pauseModel = {update = function() end}, windowModel = {setVsyncOnSelect = function() end},
			discordModel = {setPresence = function() end}, multiplayerModel = {client = {setPlaying = function() end}},
		},
		replay_stores = {taiko = {save = function() saves = saves + 1 return "local.json" end}},
		score_saver = {saveScore = function() error("must not save/submit a Taiko score") end},
	}, {__index = GameplayInteractor})
	interactor:update(0.25, false)
	t:eq(updates, 0)
	interactor:update(0.25, true)
	t:eq(updates, 1)
	t:eq(interactor:hasResult(), false)
	interactor:unloadGameplay()
	t:eq(saves, 1)
	t:eq(interactor.loaded, false)
end

---@param t testing.T
function test.core_runtime_preparation_precedes_playback_and_ui_getter(t)
	local calls = {} ---@type string[]
	local engine = {mode = "mania", chart = {inputMode = "4key"}}
	local renderer = require("rizu.gameplay.views.PlayfieldRenderer")({})
	renderer.load = function() calls[#calls + 1] = "runtime" end
	local settings = Settings.createConfig(FakeFilesystem())
	local interactor = setmetatable({load_generation = 0, loaded = false,
		game = {settings = settings, skinRegistry = {
			resolve = function() return {} end,
			createRenderer = function() return renderer end,
		}},
	}, {__index = GameplayInteractor})
	interactor.game.gameplayInteractor = interactor
	interactor.playfield = require("rizu.gameplay.Playfield")(interactor.game)
	interactor.prepareGameplayAsync = function(self)
		self.playfield:load(engine)
		calls[#calls + 1] = "play"
		self.loaded = true
		return true
	end
	t:eq(interactor:getPlayfield(), nil)
	t:assert(interactor:loadGameplayAsync({}))
	t:tdeq(calls, {"runtime", "play"})
	t:eq(interactor:getPlayfield(), interactor.playfield)
	interactor.playfield:load(engine) -- UI entry must not duplicate runtime/HUD loading.
	t:eq(#calls, 2)
	interactor.playfield:unload()
end

---@param t testing.T
function test.gameplay_preparation_failure_is_not_ready_and_tears_down(t)
	local interactor = setmetatable({load_generation = 0, game = {},
		playfield = {unload = function() end, clearSkin = function() end},
		prepareGameplayAsync = function() error("runtime failed before play") end}, {__index = GameplayInteractor})
	t:assert(not pcall(interactor.loadGameplayAsync, interactor, {}))
	t:eq(interactor:getState(), "failed")
	t:eq(interactor:getPlayfield(), nil)
	t:assert(interactor:getError():find("before play", 1, true))
end

---@param t testing.T
function test.update_advances_ready_playfield_after_session_and_pause(t)
	local calls = {} ---@type string[]
	local interactor = setmetatable({gamemode = Gamemodes.mania, loaded = false, load_state = "loading", playfield = {
		update = function(_, dt) calls[#calls + 1] = "runtime"; t:eq(dt, 0.25) end,
		updateBackgroundHud = function(_, dt) calls[#calls + 1] = "background"; t:eq(dt, 0.25) end,
		updateHud = function(_, dt) calls[#calls + 1] = "hud"; t:eq(dt, 0.25) end,
	}, gameplay_session = {update = function() calls[#calls + 1] = "session" end}, clock = {getTime = function() return 10 end}, game = {
		pauseModel = {update = function() calls[#calls + 1] = "pause" end},
	}}, {__index = GameplayInteractor})
	interactor:update(0.25)
	t:eq(#calls, 0)
	interactor.loaded = true
	interactor:update(0.25)
	t:tdeq(calls, {"session", "pause"})
	interactor.load_state = "ready"
	interactor:update(0.25)
	t:tdeq(calls, {"session", "pause", "session", "pause", "runtime", "background", "hud"})
end

---@param t testing.T
function test.after_input_pass_does_not_update_playfield_twice(t)
	local calls = {} ---@type string[]
	local interactor = setmetatable({loaded = true, load_state = "ready", gamemode = Gamemodes.taiko, playfield = {
		update = function(_, dt) calls[#calls + 1] = "runtime"; t:eq(dt, 0.25) end,
		updateBackgroundHud = function() calls[#calls + 1] = "background" end,
		updateHud = function() calls[#calls + 1] = "hud" end,
	}, gameplay_session = {update = function() calls[#calls + 1] = "session" end}, clock = {getTime = function() return 10 end}, game = {
		pauseModel = {update = function() calls[#calls + 1] = "pause" end},
	}}, {__index = GameplayInteractor})
	interactor:update(0.25, false)
	t:tdeq(calls, {"runtime", "background", "hud"})
	interactor:update(0.25, true)
	t:tdeq(calls, {"runtime", "background", "hud", "session", "pause"})
end

---@param t testing.T
function test.unload_before_loading_is_a_noop(t)
	local interactor = setmetatable({load_state = "empty", load_generation = 0, game = {}},
		{__index = GameplayInteractor})
	t:has_not_error(function()
		interactor:unloadGameplay()
		interactor:unloadGameplay()
	end)
	t:eq(interactor.load_generation, 0)
end

---@param t testing.T
function test.unload_is_idempotent_for_loading_failed_and_ready_gameplay(t)
	for _, state in ipairs({"loading", "failed", "ready"}) do
		local calls = {playfield = 0, unload = 0, skip = 0, score = 0, playing = 0, lamps = 0}
		local session = {hasResult = function() return true end}
		local replay_base = ReplayBase()
		local interactor = setmetatable({load_state = state, loaded = state == "ready", replay_stores = {},
			replay_base = replay_base,
			load_generation = 0, gameplay_session = session, gamemode = Gamemodes.mania,
			rhythm_engine = {
				setTime = function() calls.skip = calls.skip + 1 end,
				getTime = function() return 10 end,
				chartdiff = {start_time = 0, duration = 10},
				play_progress = {start_time = 0, duration = 10},
				getResult = function() return {} end,
				unload = function() calls.unload = calls.unload + 1 end,
			},
			game = {
				windowModel = {setVsyncOnSelect = function() end},
				discordModel = {setPresence = function() end},
				chartSelector = {updateLamps = function() calls.lamps = calls.lamps + 1 end},
				multiplayerModel = {client = {setPlaying = function(_, playing)
					t:eq(playing, false)
					calls.playing = calls.playing + 1
				end}},
			},
			score_saver = {saveScore = function(_, saved_session, saved_base)
				t:eq(saved_session, session)
				t:eq(saved_base, replay_base, "the score keeps the base of its own play")
				calls.score = calls.score + 1
			end},
		}, {__index = GameplayInteractor})
		interactor.playfield = {load_generation = 0, unload = function()
			t:eq(interactor.loaded, false)
			t:eq(interactor.load_generation, 1)
			calls.playfield = calls.playfield + 1
			interactor:unloadGameplay()
		end, clearSkin = function() end}
		interactor:unloadGameplay()
		interactor:unloadGameplay()
		t:eq(calls.playfield, 1)
		t:eq(calls.unload, 1)
		t:eq(interactor.rhythm_engine, nil)
		t:eq(calls.playing, 1)
		t:eq(calls.skip, state == "ready" and 1 or 0)
		t:eq(calls.score, state == "ready" and 1 or 0)
		t:eq(calls.lamps, calls.score)
		t:eq(interactor.load_generation, 1)
		t:eq(interactor:getState(), "empty")
		t:eq(interactor.gameplay_session, nil)
		t:eq(interactor:hasResult(), false)
	end
end

---@param t testing.T
function test.partial_play_is_not_saved_until_chart_end(t)
	local function make_interactor(time)
		local saves = 0
		local interactor = setmetatable({load_state = "ready", loaded = true, replay_stores = {},
			replay_base = ReplayBase(),
			load_generation = 0, gamemode = Gamemodes.mania, gameplay_session = {hasResult = function() return true end},
			rhythm_engine = {
				getTime = function() return time end,
				chartdiff = {start_time = 2, duration = 6},
				play_progress = {start_time = 2, duration = 8},
				setTime = function() end,
				getResult = function() return {} end, unload = function() end,
			},
			game = {
				windowModel = {setVsyncOnSelect = function() end},
				discordModel = {setPresence = function() end},
				chartSelector = {updateLamps = function() end},
				multiplayerModel = {client = {setPlaying = function() end}},
			},
			score_saver = {saveScore = function() saves = saves + 1 end},
		}, {__index = GameplayInteractor})
		interactor.playfield = {load_generation = 0, unload = function() end, clearSkin = function() end}
		return interactor, function() return saves end
	end

	local standalone, standalone_saves = make_interactor(12)
	local mounted ---@type string?
	standalone.game.fs = {
		mount = function(_, source) mounted = source return true end,
		unmount = function(_, source) t:eq(source, mounted) mounted = nil return true end,
	}
	standalone.game.multiplayerModel.client.isInRoom = function() return false end
	standalone.loadGameplayAsync = function(_, view)
		t:eq(view.chartfile_name, "test.osu")
		t:eq(view.location_path, view.location_dir .. "/test.osu")
		return true
	end
	t:assert(standalone:loadFileAsync([[C:\songs\test.osu]]))
	t:eq(mounted, "C:/songs/.")
	standalone:unloadGameplay()
	t:eq(mounted, nil)
	t:eq(standalone_saves(), 0)

	local partial, partial_saves = make_interactor(7.9)
	partial:unloadGameplay()
	t:eq(partial_saves(), 0)

	local after_last_note, after_last_note_saves = make_interactor(8.1)
	after_last_note:unloadGameplay()
	t:eq(after_last_note_saves(), 1)

	local complete, complete_saves = make_interactor(10)
	complete:unloadGameplay()
	t:eq(complete_saves(), 1)
end

---@param t testing.T
function test.invalid_playback_saves_locally_and_warns_once(t)
	local re = RhythmEngine()
	local res = TestChartFactory():create("4key", {{time = 2, column = 1}})
	re:setChart(res.chart, res.chartmeta, res.chartdiff)
	re:setTimingValues(TimingValues())
	re:load()
	re:setAudioEnabled(false)
	re:setPlayTime(0, 4)
	re:setTime(5)
	re.score_engine.scores.base.hitCount = 1
	re.score_engine.scores.soundsphere.accuracyAdjusted = 0.95
	local session = GameplaySession(re)
	re.time_engine.playback_rate_valid = false
	t:assert(session:hasResult())
	local warnings, saves = 0, 0
	local play = setmetatable({
		load_state = "ready", loaded = true, replay_stores = {}, load_generation = 0,
		replay_base = {}, gamemode = Gamemodes.mania, gameplay_session = session, rhythm_engine = re,
		game = {
			chartSelector = {updateLamps = function() end},
			windowModel = {setVsyncOnSelect = function() end},
			discordModel = {setPresence = function() end},
			multiplayerModel = {client = {setPlaying = function() end}},
			notifications = {post = function(_, notification)
				t:eq(notification.type, "audio_timing")
				warnings = warnings + 1
			end},
		},
		score_saver = {saveScore = function() saves = saves + 1 end},
	}, {__index = GameplayInteractor})
	play:unloadGameplay()
	play:unloadGameplay()
	t:eq(saves, 1)
	t:eq(warnings, 1)
end

---@param t testing.T
function test.dead_gauge_stops_a_manual_play_and_is_saved_at_the_end(t)
	---@param play_type string
	---@param continue_on_fail boolean
	---@param in_room boolean?
	local function make_interactor(play_type, continue_on_fail, in_room)
		local settings = Settings.createConfig(FakeFilesystem())
		settings:setBoolean(Settings.keys.gameplay.continue_on_fail, continue_on_fail)
		local healths = {isFailed = function() return true end}
		local rhythm_engine = {
			score_engine = {healthsSource = healths},
			pause = function() end,
			getTime = function() return 10 end,
			chartdiff = {start_time = 2, duration = 6},
			setTime = function() end,
			getResult = function() return {} end, unload = function() end,
		}
		local pause_model = PauseModel(settings, rhythm_engine)
		pause_model:load()
		local saves = 0
		local interactor = setmetatable({load_state = "ready", loaded = true, replay_stores = {},
			replay_base = ReplayBase(),
			load_generation = 0, gamemode = Gamemodes.mania,
			gameplay_session = {
				play_type = play_type,
				rhythm_engine = rhythm_engine,
				update = function() end,
				hasResult = function() return play_type == "manual" end,
			},
			rhythm_engine = rhythm_engine,
			clock = {getTime = function() return 10 end},
			game = {
				settings = settings,
				pauseModel = pause_model,
				windowModel = {setVsyncOnSelect = function() end},
				discordModel = {setPresence = function() end},
				chartSelector = {updateLamps = function() end},
				multiplayerModel = {client = {
					setPlaying = function() end,
					isInRoom = function() return in_room or false end,
				}},
			},
			score_saver = {saveScore = function() saves = saves + 1 end},
		}, {__index = GameplayInteractor})
		interactor.playfield = {load_generation = 0, unload = function() end, clearSkin = function() end}
		interactor:update(0, true)
		return interactor, function() return saves end
	end

	local stopped, stopped_saves = make_interactor("manual", false)
	t:eq(stopped.fail_stopped, true)
	t:eq(stopped.game.pauseModel.state, "pause")
	stopped:changePlayState("play")
	t:eq(stopped.game.pauseModel.state, "pause")
	stopped:changePlayState("retry")
	t:eq(stopped.game.pauseModel.state, "pause-retry")
	stopped:unloadGameplay()
	t:eq(stopped_saves(), 1)

	local continued, continued_saves = make_interactor("manual", true)
	t:eq(continued.fail_stopped, nil)
	continued:unloadGameplay()
	t:eq(continued_saves(), 1)

	local multiplayer, multiplayer_saves = make_interactor("manual", false, true)
	t:eq(multiplayer.fail_stopped, nil)
	multiplayer:unloadGameplay()
	t:eq(multiplayer_saves(), 1)

	local replay = make_interactor("replay", false)
	t:eq(replay.fail_stopped, nil)
	t:eq(replay:isFailed(), false)
end

---@param t testing.T
function test.mania_attempt_binds_the_new_engine_and_input(t)
	local chart = TestChartFactory():create("4key", {{time = 1, column = 1}})
	chart.chartmeta.artist = "Artist"
	chart.chartmeta.title = "Song"
	chart.chartmeta.name = "Expert"
	---@type rizu.DiscordPresence
	local presence = {}
	---@type rizu.RhythmEngine?, rizu.RhythmEngine?
	local bound, calibrated
	local game = {
		computeContext = chart,
		discordModel = {setPresence = function(_, value) presence = value end},
		global_timer = require("rizu.game.GlobalTimer")(),
		settings = Settings.createConfig(FakeFilesystem()),
		configModel = {configs = {gamemodes = {}, input = {["4key"] = {{{"a", "keyboard", 1}}}}}},
		resource_loader = {resources = {}},
		resultController = {clearReplay = function() end},
		pauseModel = {setRhythmEngine = function(_, engine) bound = engine end},
		offsetController = {
			setRhythmEngine = function(_, engine) calibrated = engine end,
			updateAudioOffset = function() end,
		},
	}
	local play = GameplayInteractor(game --[[@as any]])
	play.audio_disabled = true
	play.gamemode = Gamemodes.mania
	play:setReplayBase(ReplayBase())
	play:loadAttempt(false)
	play:play()
	t:tdeq(presence, {details = "Artist - Song", state = "Playing [Expert]"})
	t:eq(bound, play.rhythm_engine)
	t:eq(calibrated, play.rhythm_engine)
	play:receive({name = "inputchanged", "keyboard", 1, "a", true})
	t:eq(#assert(play.gameplay_session).replay_recorder.frames, 1)
	play:finish()
	local result = assert(play.result) --[[@as rizu.gamemodes.mania.ScoreResult]]
	play:unload()
	t:eq(play.rhythm_engine, nil)
	t:eq(result.mode, "mania")
	t:assert(result.score_engine.judgesSource)
end

return test
