local FakeFilesystem = require("fs.FakeFilesystem")
local Scores = require("rizu.api.Scores")
local Settings = require("rizu.config.Settings")
local Timings = require("sea.chart.Timings")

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
	return Scores(selector --[[@as any]], {} --[[@as any]]), selector, listener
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
	local scores_with_controller = Scores(selector --[[@as any]], {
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

---@param t testing.T
function test.local_profile_scores_preserve_positional_api(t)
	local scores, selector = createScores()
	local received ---@type rizu.api.Scores.ProfileScoresPage?
	local mode_seen ---@type rizu.api.Scores.ProfileMode?
	local err ---@type string?
	selector.library = {
		getLocalProfileScoresAsync = function(_, inputmode, sort_key, page, page_size, mode)
			t:eq(inputmode, "4key")
			t:eq(sort_key, "speed")
			t:eq(page, 2)
			t:eq(page_size, 5)
			mode_seen = mode
			return {items = {}, total = 0, page = page, page_size = page_size, max_page = 1, sort_key = sort_key, column = "rating_speed"}
		end,
	}
	local function receive(result, message)
		received, err = result, message
	end

	scores:getLocalProfileScores("4key", "speed", 2, 5, receive)
	t:eq(assert(received).page, 2)
	t:eq(err, nil)
	t:eq(mode_seen, nil)

	scores:getLocalProfileScores("4key", "speed", 2, 5, receive, "recent")
	t:eq(assert(received).page, 2)
	t:eq(err, nil)
	t:eq(mode_seen, "recent")

	selector.library.getLocalProfileScoresAsync = function() error("read failed", 0) end
	scores:getLocalProfileScores("4key", "speed", 2, 5, receive, "top")
	t:eq(received, nil)
	t:eq(err, "read failed")
end

---@param t testing.T
function test.fake_local_profile_scores_modes_and_pages(t)
	local scores = require("rizu.api.fake.FakeScores")()
	local result ---@type rizu.api.Scores.ProfileScoresPage?
	local function receive(page, err)
		t:eq(err, nil)
		result = page
	end

	scores:getLocalProfileScores("4key", "overall", 1, 5, receive)
	local top = assert(result)
	t:eq(top.total, 12)
	t:eq(top.max_page, 3)
	t:eq(#top.items, 5)
	t:eq(top.items[1].id, 1)
	t:eq(top.items[1].chartdiff_inputmode, "4key")
	t:eq(top.items[1].title, "Aurora 1")

	scores:getLocalProfileScores("4key", "overall", 1, 5, receive, "top")
	t:tdeq(result, top)
	scores:getLocalProfileScores("4key", "speed", 1, 5, receive, "top")
	t:assert(assert(result).items[1].id ~= top.items[1].id)

	scores:getLocalProfileScores("4key", "overall", 1, 24, receive, "recent")
	local recent = assert(result)
	t:eq(recent.total, 24)
	t:eq(recent.items[1].id, 24)
	t:eq(recent.items[13].id, 12)
	t:eq(recent.items[1].hash, recent.items[13].hash, "Recent includes repeated plays of the same chart")
	t:assert(recent.items[1].created_at > recent.items[2].created_at)

	scores:getLocalProfileScores("4key", "speed", 99, 5, receive, "recent")
	local last = assert(result)
	t:eq(last.page, 5)
	t:eq(last.max_page, 5)
	t:eq(#last.items, 4)
	t:eq(last.items[4].id, 1)
end

return test
