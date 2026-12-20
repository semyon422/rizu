local class = require("class")
local RatingCalc = require("sea.leaderboards.RatingCalc")

---@class sea.access.UserScores
---@operator call: sea.access.UserScores
local UserScores = class()

---@class sea.access.UserScores.Chartmeta
---@field hash string
---@field index integer
---@field title string?
---@field title_unicode string?
---@field artist string?
---@field artist_unicode string?
---@field name string?
---@field creator string?
---@field level number?
---@field format sea.ChartFormat?
---@field inputmode string?

---@class sea.access.UserScores.Chartdiff
---@field hash string
---@field index integer
---@field mode sea.Gamemode
---@field inputmode string?
---@field rate number
---@field duration number?
---@field start_time number?
---@field notes_count integer?

---@class sea.access.UserScores.Mods
---@field rate number
---@field rate_type sea.RateType
---@field mode sea.Gamemode
---@field nearest boolean
---@field tap_only boolean
---@field const boolean
---@field custom boolean
---@field modifiers sea.Modifier[]

---@class sea.access.UserScores.Score
---@field id integer
---@field rating number
---@field rating_calc sea.RatingCalc
---@field accuracy number
---@field norm_accuracy number
---@field created_at integer
---@field grade string
---@field mods sea.access.UserScores.Mods
---@field chartmeta sea.access.UserScores.Chartmeta?
---@field chartdiff sea.access.UserScores.Chartdiff?

---@param leaderboards sea.Leaderboards
function UserScores:new(leaderboards)
	self.leaderboards = leaderboards
end

---@param lb sea.Leaderboard
---@param user_id integer
---@return sea.Chartplayview[]
function UserScores:getBestChartplays(lb, user_id)
	local cached = self.bestChartplays

	if cached and cached.lb_id == lb.id and cached.user_id == user_id then
		return cached.chartplayviews
	end

	local chartplayviews = self.leaderboards:getBestChartplaysFull(lb, user_id)
	self.bestChartplays = {lb_id = lb.id, user_id = user_id, chartplayviews = chartplayviews}
	return chartplayviews
end

---@param cpv sea.Chartplayview
---@param rating_calc sea.RatingCalc
---@return sea.access.UserScores.Score
local function make_score(cpv, rating_calc)
	local chartmeta = cpv.chartmeta
	local chartdiff = cpv.chartdiff
	---@type sea.Modifier[]
	local modifiers = {}
	for i, modifier in ipairs(cpv.modifiers or {}) do
		modifiers[i] = {id = modifier.id, version = modifier.version, value = modifier.value}
	end

	---@type sea.access.UserScores.Score
	local score = {
		id = cpv.chartplay_id,
		rating = cpv[RatingCalc:column(rating_calc)],
		rating_calc = rating_calc,
		accuracy = cpv.accuracy,
		norm_accuracy = cpv:getNormAccuracy(),
		created_at = cpv.created_at,
		grade = cpv:getGrade(),
		mods = {
			rate = cpv.rate,
			rate_type = cpv.rate_type,
			mode = cpv.mode,
			nearest = cpv.nearest,
			tap_only = cpv.tap_only,
			const = cpv.const,
			custom = cpv.custom,
			modifiers = modifiers,
		},
	}

	if chartmeta then
		score.chartmeta = {
			hash = chartmeta.hash,
			index = chartmeta.index,
			title = chartmeta.title,
			title_unicode = chartmeta.title_unicode,
			artist = chartmeta.artist,
			artist_unicode = chartmeta.artist_unicode,
			name = chartmeta.name,
			creator = chartmeta.creator,
			level = chartmeta.level,
			format = chartmeta.format,
			inputmode = chartmeta.inputmode,
		}
	end

	if chartdiff then
		score.chartdiff = {
			hash = chartdiff.hash,
			index = chartdiff.index,
			mode = chartdiff.mode,
			inputmode = chartdiff.inputmode,
			rate = chartdiff.rate,
			duration = chartdiff.duration,
			start_time = chartdiff.start_time,
			notes_count = chartdiff.notes_count,
		}
	end

	return score
end

---@param lb sea.Leaderboard
---@param user_id integer
---@param category "top"|"first"|"recent"
---@return sea.access.UserScores.Score[]
function UserScores:getScores(lb, user_id, category)
	---@type sea.Chartplayview[]
	local chartplayviews = {}

	if category == "top" then
		chartplayviews = self:getBestChartplays(lb, user_id)
	elseif category == "first" then
		chartplayviews = self.leaderboards:getFirstPlaceChartplaysFull(lb, user_id)
	elseif category == "recent" then
		chartplayviews = self.leaderboards:getRecentChartplaysFull(lb, user_id)
	end

	---@type sea.access.UserScores.Score[]
	local scores = {}
	for i, cpv in ipairs(chartplayviews) do
		scores[i] = make_score(cpv, lb.rating_calc)
	end
	return scores
end

return UserScores
