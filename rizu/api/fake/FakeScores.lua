local Events = require("rizu.api.Events")
local Scoring = require("rizu.engine.scoring.Scoring")
local Timings = require("sea.chart.Timings")

---`rizu.api.Scores` with made-up scores, see that file for what each function does.
---@class rizu.api.fake.FakeScores : rizu.api.Events
---@operator call: rizu.api.fake.FakeScores
---@field items rizu.api.Score[]
---@field selected rizu.api.Score?
---@field deleted {[integer]: boolean}
local FakeScores = Events + {}

function FakeScores:new()
	Events.new(self)
	self.source = "local"
	self.items = {}
	self.chart_id = 0
	self.deleted = {}
end

---The fake game calls this when another chart is selected.
---@param chart rizu.api.Chart?
function FakeScores:setChart(chart)
	self.chart_id = chart and chart.chartfile_id or 0
	self:refresh()
end

function FakeScores:refresh()
	self.items = {}
	self.selected = nil
	local online = self.source == "online"
	for i = 1, self.chart_id % 6 do
		local score = {
			id = self.chart_id * 10 + i,
			score = 9900 - i * 350, accuracy = 0.012 + i * 0.004, rating = 20 - i,
			rate = i == 3 and 1.1 or 1, const = i == 2, modifiers = {}, pause_count = 0, miss_count = i * 2,
			created_at = os.time() - i * 86400 * 3,
			user_name = online and ("Player %d"):format(i) or nil,
		}
		if online or not self.deleted[score.id] then
			table.insert(self.items, score)
		end
	end
	self:emit("scores_changed", false)
end

---@param score rizu.api.Score
function FakeScores:delete(score)
	if self.source == "local" then
		for _, item in ipairs(self.items) do
			if item == score then
				self.deleted[score.id] = true
				self:refresh()
				return true
			end
		end
	end
	return false, "Expected a current local score"
end

function FakeScores:getCount() return #self.items end
function FakeScores:get(index) return self.items[index] end
function FakeScores:isLoading() return false end
function FakeScores:getSource() return self.source end

function FakeScores:setSource(source)
	self.source = source
	self:refresh()
end

function FakeScores:select(index) self.selected = self.items[index] or self.selected end
function FakeScores:getSelected() return self.selected end

---The fake play config has no judging: the leaderboard shows normalscore.
function FakeScores:getAccuracySystem() end

---@param score rizu.api.Score
function FakeScores:getAccuracy(score) return ("%0.02fms"):format(score.accuracy * 1000) end

local normalscore = Scoring(Timings("sphere"))

---@param score rizu.api.Score
function FakeScores:getGrade(score) return normalscore:getGrade(score.accuracy), normalscore end

---There is no game to replay the score: `rizu.api.fake.FakeResult` shows the same play for every score.
function FakeScores:getTotalRatings(f) f({pp = 4321.2, rizu = 1235.2}) end

FakeScores.getLocalProfileModes = require("rizu.api.Scores").getLocalProfileModes

function FakeScores:getLocalProfile(inputmode, f)
	f({
		inputmode = inputmode, rating = 32.87, accuracy = 0.9684, play_time = 534240, play_count = 4120,
		skills = {speed = 34.82, stamina = 31.40, jacks = 29.15, technical = 36.10},
	}, nil)
end

---@class rizu.api.fake.FakeScores.ProfileScore
---@field id integer
---@field hash string
---@field index integer
---@field title string
---@field artist string
---@field chart_name string
---@field chartdiff_inputmode string
---@field mode string
---@field pass boolean
---@field accuracy number
---@field rate number
---@field modifiers table[]
---@field rating_rizu number
---@field rating_speed number
---@field rating_stamina number
---@field rating_jacks number
---@field rating_technical number

---Made-up personal bests, with a different order for each skillset.
---@param inputmode string
---@param sort_key string
---@param page integer
---@param page_size integer
---@param f fun(result: table?, err: string?)
function FakeScores:getLocalProfileScores(inputmode, sort_key, page, page_size, f)
	---@type {[string]: "rating_rizu"|"rating_speed"|"rating_stamina"|"rating_jacks"|"rating_technical"}
	local columns = {
		overall = "rating_rizu",
		speed = "rating_speed",
		stamina = "rating_stamina",
		jacks = "rating_jacks",
		technical = "rating_technical",
	}
	local column = columns[sort_key] or "rating_rizu"
	---@type rizu.api.fake.FakeScores.ProfileScore[]
	local rows = {}
	for i = 1, 12 do
		rows[i] = {
			id = i, hash = ("%032x"):format(i), index = 1,
			title = ("Aurora %d"):format(i), artist = "Nine Lanterns", chart_name = "Insane",
			chartdiff_inputmode = inputmode, mode = "mania", pass = true,
			accuracy = 0.012 + i * 0.001, rate = i % 3 == 0 and 1.1 or 1, modifiers = {},
			rating_rizu = 38 - i * 0.5,
			rating_speed = 28 + (i * 3 % 13) * 0.5,
			rating_stamina = 28 + (i * 5 % 13) * 0.5,
			rating_jacks = 28 + (i * 7 % 13) * 0.5,
			rating_technical = 28 + (i * 11 % 13) * 0.5,
		}
	end
	table.sort(rows, function(a, b) return a[column] > b[column] end)
	local total = #rows
	local max_page = math.max(1, math.ceil(total / page_size))
	page = math.max(1, math.min(page, max_page))
	---@type rizu.api.fake.FakeScores.ProfileScore[]
	local items = {}
	for i = (page - 1) * page_size + 1, math.min(page * page_size, total) do
		items[#items + 1] = rows[i]
	end
	f({
		items = items, total = total, page = page, page_size = page_size,
		max_page = max_page, sort_key = sort_key, column = column,
	}, nil)
end

FakeScores.session_start = os.time()
function FakeScores:getSessionStart() return self.session_start end
function FakeScores:getSessionStats(f) f({plays = 6, firsts = 2, best_rating = 24.12, best_pp = 312.4, best_rizu = 28.5}) end

function FakeScores:loadSelectedResult(f) f(self.selected ~= nil) end

return FakeScores
