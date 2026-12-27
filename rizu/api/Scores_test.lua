local FakeFilesystem = require("fs.FakeFilesystem")
local Scores = require("rizu.api.Scores")
local Settings = require("rizu.config.Settings")
local Timings = require("sea.chart.Timings")
local ScoreSelector = require("rizu.select.ScoreSelector")
local SelectionCoordinator = require("rizu.select.SelectionCoordinator")
local SelectionState = require("rizu.select.SelectionState")
local TestLibraryFactory = require("rizu.select.TestLibraryFactory")

local test = {}

---@return rizu.api.Scores scores
---@return table selector
---@return fun(event: table) send
local function createScores()
	local listener
	local items = {{id = 1}, {id = 2}}
	local selector = {
		source = "local",
		onChanged = function(_, f) listener = f end,
		getScoreCount = function() return #items end,
		getScoreAt = function(_, i) return items[i] end,
		isScoreLoading = function() return false end,
		getScoreSource = function(self) return self.source end,
		setScoreSource = function(self, source) self.source = source end,
		pullScore = function() end,
		chartplay = nil,
		chartview = {chartmeta_mode = "mania", format = "osu", chartmeta_timings = Timings("sphere")},
		settings = Settings.createConfig(FakeFilesystem()),
	}
	return Scores({scoreSelector = selector} --[[@as any]], {}), selector, listener
end

---@param t testing.T
function test.delete_only_current_local_score(t)
	local factory = TestLibraryFactory()
	local library = factory:create()
	factory:createScore(library, {id = 41, hash = "a", rate = 1, rating = 5})
	factory:createScore(library, {id = 17, hash = "a", rate = 1, rating = 2})
	local settings = Settings.createConfig(FakeFilesystem())
	local config = {configs = {select = {}, filters = {score = {{name = "No filter"}}}}}
	local selector = ScoreSelector(config, settings, library, {}, {}, SelectionState())
	local refreshed = false
	local charts = {onChanged = function() end, noDebounceRefresh = function() refreshed = true end}
	local coordinator = SelectionCoordinator(charts, selector, {onChanged = function() end}, {}, {})
	local scores = Scores(coordinator, {})
	local chart = {hash = "a", index = 1}
	selector:setChart(chart)
	local score = assert(scores:get(1))
	t:eq(score.id, 41)
	local uncached = {chartfile_id = 2}
	selector:setChart(uncached)
	t:eq(scores:getCount(), 0)
	t:eq(scores:delete(score), false)
	selector:setChart(chart)
	t:eq(scores:delete(score), false, "old row with the same id")
	local current = assert(scores:get(1))
	settings:setChoice(Settings.keys.select.score_source, "online")
	t:eq(scores:delete(current), false)
	settings:setChoice(Settings.keys.select.score_source, "local")
	t:eq(library.database.models.chartplays:count(), 2)
	local delete = library.deleteChartplay
	library.deleteChartplay = function() error("write failed", 0) end
	t:tdeq({scores:delete(current)}, {false, "write failed"})
	t:eq(scores:get(1), current)
	t:eq(refreshed, false)
	library.deleteChartplay = delete
	t:assert(scores:delete(current))
	t:eq(refreshed, true)
	t:eq(scores:getCount(), 1)
	t:eq(assert(scores:getSelected()).id, 17)
	t:eq(library.database.models.chartplays:count(), 1)
	local stale = assert(scores:get(1))
	library.database.models.chartplays:update({replay_hash = "replacement"}, {id = 17})
	t:eq(scores:delete(stale), false)
	t:eq(assert(library.database.models.chartplays:find({id = 17})).replay_hash, "replacement")
	library:unload()
end

---@param t testing.T
function test.pending_local_scores_cannot_be_deleted_or_restore_a_cleared_list(t)
	local settings = Settings.createConfig(FakeFilesystem())
	local config = {configs = {select = {}, filters = {score = {{name = "No filter"}}}}}
	local pending ---@type thread?
	local library = {
		getChartplaysForChartmetaAsync = function(_, chart)
			if chart.hash == "b" then
				pending = coroutine.running()
				coroutine.yield()
			end
			return {{id = 1, accuracy = 0.02}}
		end,
		deleteChartplay = function() return true end,
	}
	local selector = ScoreSelector(config, settings, library, {}, {}, SelectionState())
	local coordinator = SelectionCoordinator({onChanged = function() end}, selector, {onChanged = function() end}, {}, {})
	local scores = Scores(coordinator, {})
	local a, b = {hash = "a", index = 1}, {hash = "b", index = 1}
	selector:setChart(a)
	local old = assert(scores:get(1))
	selector:setChart(b)
	t:eq(scores:delete(old), false)
	selector:setChart(nil)
	t:assert(coroutine.resume(assert(pending)))
	t:eq(scores:getCount(), 0)
	t:eq(scores:getSelected(), nil)
end

---@param t testing.T
function test.list_and_source(t)
	local scores, selector, send = createScores()
	local loading
	scores:on("scores_changed", function(l) loading = l end)

	t:eq(scores:getCount(), 2)
	t:eq(scores:get(2).id, 2)
	t:eq(scores:get(3), nil)
	send({type = "score_items_changed", loading = true})
	t:eq(loading, true)
	send({type = "score_items_changed"})
	t:eq(loading, false)

	scores:setSource("online")
	t:eq(scores:getSource(), "online")
	t:eq(selector.source, "online")
end

---@param t testing.T
function test.load_selected_result_reports_why_it_failed(t)
	local scores, selector = createScores()
	local result
	scores:loadSelectedResult(function(ok, err) result = {ok, err} end)
	t:tdeq(result, {false})

	selector.chartplay = {id = 1}
	local scores_with_controller = Scores({scoreSelector = selector} --[[@as any]], {
		replayNoteChartAsync = function() error("replay is gone") end,
	} --[[@as any]])
	scores_with_controller:loadSelectedResult(function(ok, err) result = {ok, err} end)
	t:eq(result[1], false)
	t:assert(tostring(result[2]):find("replay is gone", 1, true))
end

---@param t testing.T
function test.normalscore_for_rizu_timings(t)
	local scores, selector = createScores()
	local score = {id = 1, accuracy = 0.021} --[[@as any]]
	t:eq(scores:getAccuracy(score), "21.00ms")
	t:tdeq({scores:getGrade(score)}, {"A", scores:getAccuracySystem()})

	local settings = selector.settings
	settings:setBoolean(Settings.keys.replay_base.auto_timings, false)
	settings:setChoice(Settings.keys.timings.system, "sphere")
	t:eq(scores:getAccuracy(score), "21.00ms", "Rizu timings are scored with normalscore")
end

---@param t testing.T
function test.picked_system_shows_the_rescored_accuracy(t)
	local scores, selector = createScores()
	local settings = selector.settings
	settings:setBoolean(Settings.keys.replay_base.auto_timings, false)
	settings:setNumber(Settings.keys.timings.osuod, 7)
	settings:setNumber(Settings.keys.timings.osu_score_version, 2)
	t:eq(assert(scores:getAccuracySystem()):getName(), "osu!mania V2 OD7")

	t:eq(scores:getAccuracy({id = 1, accuracy = 0.02, rescored_accuracy = 0.9512} --[[@as any]]), "95.12%")
	t:eq(scores:getAccuracy({id = 2, accuracy = 0.02} --[[@as any]]), nil, "no hits")
	t:eq(scores:getGrade({id = 1, accuracy = 0.02, rescored_accuracy = 0.9512} --[[@as any]]), "S")
	t:eq(scores:getGrade({id = 2, accuracy = 0.02} --[[@as any]]), nil)
end

---@param t testing.T
function test.auto_timings_show_the_chart_system(t)
	local scores, selector = createScores()
	selector.chartview.chartmeta_timings = Timings("osuod", 8)
	t:eq(assert(scores:getAccuracySystem()):getName(), "osu!mania V1 OD8")
	t:eq(scores:getAccuracy({id = 1, accuracy = 0.02, rescored_accuracy = 0.9512} --[[@as any]]), "95.12%")
end

---@param t testing.T
function test.normalscore_without_rescoring(t)
	local scores, selector = createScores()
	selector.chartview.chartmeta_timings = Timings("osuod", 8)
	local score = {id = 1, accuracy = 0.021, rescored_accuracy = 0.9512} --[[@as any]]

	selector.settings:setBoolean(Settings.keys.select.rescore, false)
	t:eq(scores:getAccuracySystem(), nil)
	t:eq(scores:getAccuracy(score), "21.00ms")
	selector.settings:setBoolean(Settings.keys.select.rescore, true)

	selector.source = "online"
	selector.settings:setChoice(Settings.keys.select.score_source, "online")
	t:eq(scores:getAccuracySystem(), nil, "the server has no hits")
	selector.settings:setChoice(Settings.keys.select.score_source, "local")

	selector.chartview.chartmeta_mode = "taiko"
	t:eq(scores:getAccuracySystem(), nil)
end

---@param t testing.T
function test.local_profile(t)
	local scores, selector = createScores()
	selector.library = {
		getLocalProfileAsync = function(_, inputmode)
			return {inputmode = inputmode}
		end,
	}
	local profile, err
	local function receive(result, message)
		profile, err = result, message
	end
	scores:getLocalProfile(scores:getLocalProfileModes()[5], receive)
	t:tdeq(profile, {inputmode = "7key1scratch"})
	t:eq(err, nil)

	selector.library.getLocalProfileAsync = function() error("read failed", 0) end
	scores:getLocalProfile("4key", receive)
	t:eq(profile, nil)
	t:eq(err, "read failed")
end

---@param t testing.T
function test.session_stats(t)
	local scores, selector = createScores()
	local since ---@type integer?
	selector.library = {
		getSessionStatsAsync = function(_, time)
			since = time
			return {plays = 3, best_rating = 23.5, firsts = 1}
		end,
	}
	local stats ---@type rizu.api.Scores.SessionStats?
	scores:getSessionStats(function(s) stats = s end)
	t:eq(since, scores:getSessionStart())
	t:tdeq(stats, {plays = 3, best_rating = 23.5, firsts = 1})

	selector.library.getSessionStatsAsync = function() end
	scores:getSessionStats(function(s) stats = s end)
	t:eq(stats, nil, "library not loaded")
end

return test
