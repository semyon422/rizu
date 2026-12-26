local thread = require("thread")
local Events = require("rizu.api.Events")
local Scoring = require("rizu.engine.scoring.Scoring")
local ScoreStore = require("rizu.select.stores.ScoreStore")
local Timings = require("sea.chart.Timings")

--[[
The scores of the selected chart: the leaderboard on song select and on the result screen.

	local scores = ui.api.scores
	for i = 1, scores:getCount() do
		local score = scores:get(i)
		drawRow(score.user_name, score.accuracy, score.rate)
	end
	scores:on("scores_changed", function(loading) ... end)

The list follows the selected chart by itself.
]]

---A row of the leaderboard. Only the fields below are the contract; the game's row has more,
---and they can be renamed at any time.
---@class rizu.api.Score
---@field id integer
---@field score number 0..10000, from accuracy.
---@field accuracy number Seconds. Normalscore accuracy: lower is better.
---@field rating number
---@field rate number How many times faster than normal the music played.
---@field const boolean Constant scroll speed.
---@field modifiers table[] The mutators the play was made with.
---@field columns_order integer[]? nil for the original order.
---@field pause_count integer
---@field miss_count integer
---@field created_at integer Unix time.
---@field user_name string? Online scores only.
---@field user_avatar string? Online scores only. A url for `ui.api.online:getAvatar()`.
---@field rescored_accuracy number? Internal, use `rizu.api.Scores:getAccuracy()`.

---@class rizu.api.Scores.LocalProfile
---@field inputmode string After modifiers.
---@field rating number Rizu rating.
---@field accuracy number Normalized, 0..1. Zero without a pass.
---@field play_time number Seconds at the rates played.
---@field play_count integer Includes failed plays.
---@field skills sea.access.UserProfile.Skills

---@class rizu.api.Scores.SessionStats
---@field plays integer
---@field firsts integer Charts where one of the plays is #1 of the local leaderboard.
---@field best_rating number? ENPS-based, `rizu.api.Score.rating`.
---@field best_pp number? osu! PP.
---@field best_rizu number? Rizu Rating.

---@alias rizu.api.Scores.Source
---| "local" # Scores set on this computer.
---| "online" # The server's leaderboard for the chart.

---@alias rizu.api.Scores.Event
---| "scores_changed" # The list was replaced. Arguments: loading, true while the new list is on its way.

---@class rizu.api.Scores : rizu.api.Events
---@operator call: rizu.api.Scores
---@field on fun(self: rizu.api.Scores, event: rizu.api.Scores.Event, f: function): fun()
---@field private selector rizu.select.ScoreSelector
---@field private chart_selector rizu.select.ChartSelector
---@field private result_controller sphere.ResultController
---@field private session_start integer
local Scores = Events + {}

---@param selector rizu.select.ScoreSelector
---@param result_controller sphere.ResultController
---@param chart_selector rizu.select.ChartSelector
function Scores:new(selector, result_controller, chart_selector)
	Events.new(self)
	self.selector = selector
	self.chart_selector = chart_selector
	self.result_controller = result_controller
	self.session_start = os.time()
	selector:onChanged(function(event)
		if event.type == "score_items_changed" then
			self:emit("scores_changed", event.loading and true or false)
		end
	end)
end

---@return integer
function Scores:getCount() return self.selector:getScoreCount() end

---@param index integer
---@return rizu.api.Score? score nil outside 1..getCount()
function Scores:get(index) return self.selector:getScoreAt(index) --[[@as rizu.api.Score?]] end

---@return boolean
function Scores:isLoading() return self.selector:isScoreLoading() end

---@return rizu.api.Scores.Source
function Scores:getSource() return self.selector:getScoreSource() end

---Switches the list and loads it again.
---@param source rizu.api.Scores.Source
function Scores:setSource(source)
	self.selector:setScoreSource(source)
end

---Loads the list again for the selected chart.
---Call it when a screen with a score list is entered: loading may have started before the screen subscribed.
function Scores:refresh() self.selector:pullScore() end

---@param index integer
function Scores:select(index) self.selector:scrollScore(nil, index) end

---@return rizu.api.Score? score
function Scores:getSelected() return self.selector.chartplay --[[@as rizu.api.Score?]] end

---Deletes a row of the current local leaderboard. Keeps the replay file.
---@param score rizu.api.Score
---@return boolean ok
---@return string? err
function Scores:delete(score)
	local store = self.selector.store
	local index = store:getItemIndex(score.id)
	if self:getSource() ~= "local" or store.itemsSource ~= "local" or not score.id or self:get(index) ~= score then
		return false, "Expected a current local score"
	end
	local library = self.selector.library
	local ok, deleted = pcall(library.deleteChartplay, library, score)
	if not ok then
		return false, tostring(deleted)
	end
	if not deleted then
		self:refresh()
		return false, "Score no longer exists"
	end
	store:remove(index)
	-- Play rows, lamps and played filters also depend on this score.
	self.chart_selector:noDebounceRefresh()
	return true
end

-- Accuracy

local normalscore = Scoring(Timings("sphere"))

---The system the leaderboard shows accuracies in: the one picked in the play config, or the selected
---chart's auto timings. nil for normalscore: online scores, other gamemodes, or rescoring turned off.
---@return rizu.engine.scoring.Scoring?
function Scores:getAccuracySystem()
	return ScoreStore.getScoring(self.selector.settings, self.selector.chartview)
end

---Local scores of another system were scored again from their stored hits when the list was loaded.
---@param self rizu.api.Scores
---@param score rizu.api.Score
---@return rizu.engine.scoring.Scoring scoring
---@return number? accuracy nil for local scores without hits.
local function getScoredAccuracy(self, score)
	local scoring = self:getAccuracySystem() or normalscore
	if scoring:isNormalscore() then
		return scoring, score.accuracy
	end
	return scoring, score.rescored_accuracy
end

---The accuracy of a score in getAccuracySystem(), as text such as "98.50%".
---@param score rizu.api.Score
---@return string? accuracy nil when it cannot be scored: local scores without hits.
function Scores:getAccuracy(score)
	local scoring, accuracy = getScoredAccuracy(self, score)
	return accuracy and scoring:formatAccuracy(accuracy)
end

---The grade of a score in getAccuracySystem(), such as "S", and the system for its color.
---@param score rizu.api.Score
---@return string? grade nil when it cannot be scored, see getAccuracy().
---@return rizu.engine.scoring.Scoring scoring
function Scores:getGrade(score)
	local scoring, accuracy = getScoredAccuracy(self, score)
	return accuracy and scoring:getGrade(accuracy), scoring
end

---The player's totals over their local scores: osu! PP, the weighted sum of the best play of each
---chart, and Rizu, split equally between the overall top 20 average and the mean of four
---skillset top 20 averages. Each list counts one play per chart. Computed in the background
---on each call. The callback receives nil before the library is loaded.
---@param f fun(totals: {pp: number, rizu: number}?)
function Scores:getTotalRatings(f)
	thread.coro(function()
		local ok, totals = pcall(self.selector.library.getTotalRatingsAsync, self.selector.library)
		if not ok then
			print("failed to get total ratings:", totals)
		end
		f(ok and totals or nil)
	end)()
end

---Input modes in local profile picker order.
---@return string[]
function Scores:getLocalProfileModes()
	return {
		"4key", "5key", "6key", "7key", "7key1scratch", "8key",
		"9key", "10key", "12key", "14key", "14key2scratch",
	}
end

---Reads the local mania profile in the background. Nil before the library loads or on error.
---@param inputmode string e.g. "4key"
---@param f fun(profile: rizu.api.Scores.LocalProfile?, err: string?)
function Scores:getLocalProfile(inputmode, f)
	thread.coro(function()
		local library = self.selector.library
		local ok, profile = pcall(library.getLocalProfileAsync, library, inputmode)
		if not ok then
			return f(nil, tostring(profile))
		end
		f(profile, nil)
	end)()
end

---Reads the local profile's scores in the background, sorted by a Rizu rating column.
---@param inputmode string
---@param sort_key string
---@param page integer
---@param page_size integer
---@param f fun(result: table?, err: string?)
function Scores:getLocalProfileScores(inputmode, sort_key, page, page_size, f)
	thread.coro(function()
		local library = self.selector.library
		local ok, result = pcall(library.getLocalProfileScoresAsync, library, inputmode, sort_key, page, page_size)
		if not ok then
			return f(nil, tostring(result))
		end
		f(result, nil)
	end)()
end

---Unix time the game started at.
---@return integer
function Scores:getSessionStart() return self.session_start end

---The local plays since the game started: how many, on how many charts one of them is the local #1, and the
---best ratings of the passed ones, nil before the first pass. In the background: f gets nil before the library
---is loaded.
---@param f fun(stats: rizu.api.Scores.SessionStats?)
function Scores:getSessionStats(f)
	thread.coro(function()
		local ok, stats = pcall(self.selector.library.getSessionStatsAsync, self.selector.library, self.session_start)
		if not ok then
			print("failed to get session stats:", stats)
		end
		f(ok and stats or nil)
	end)()
end

---Replays the selected score in the background so the result screen can show it.
---f gets false when there is no selected score or its replay could not be loaded.
---@param f fun(ok: boolean, err: string?)
function Scores:loadSelectedResult(f)
	local chartplay = self.selector.chartplay
	if not chartplay then
		return f(false)
	end
	thread.coro(function()
		local ok, err = pcall(function()
			self.result_controller:replayNoteChartAsync("result", chartplay)
		end)
		if not ok then
			print("failed to load score:", err)
		end
		f(ok, not ok and tostring(err) or nil)
	end)()
end

return Scores
