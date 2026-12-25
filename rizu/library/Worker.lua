local class = require("class")
local Processor = require("rizu.library.Processor")
local Database = require("rizu.library.Database")
local ChartviewsRepo = require("rizu.library.repos.ChartviewsRepo")
local ChartsRepo = require("sea.chart.repos.ChartsRepo")
local ChartplayHitsRepo = require("rizu.library.repos.ChartplayHitsRepo")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")
local TotalRating = require("sea.leaderboards.TotalRating")
local RemoteCatalogLoader = require("rizu.library.RemoteCatalogLoader")

---@class rizu.library.Worker
---@operator call: rizu.library.Worker
---@field library rizu.library.Library
---@field db rizu.library.Database
---@field processor rizu.library.Processor
---@field errors string[]
---@field needStop boolean?
local Worker = class()

---@param library rizu.library.Library
---@param fs fs.IFilesystem
---@param workingDirectory string
---@param timer time.ITimer
function Worker:new(library, fs, workingDirectory, timer)
	self.library = library
	self.db = Database(fs)
	self.processor = Processor(function()
		library:notifyChartsChanged()
	end, self.db, fs, workingDirectory, timer)
	self.errors = {}
end

function Worker:load()
	self.db:load()

	function self.processor.checkProgress(processor)
		if #processor.errors > 0 then
			for _, err in ipairs(processor.errors) do
				table.insert(self.errors, err)
			end
			processor.errors = {}
		end

		self.library:updateProgress({
			stage = processor.stage,
			total = processor.chartfiles_count,
			current = processor.chartfiles_current,
			label = processor.stage_label,
			errorCount = processor.errorCount
		}, self.errors)
		self.errors = {}

		if self.needStop then
			processor.needStop = true
			self.needStop = false
		end
	end
end

function Worker:unload()
	self.db:unload()
end

function Worker:stopTask()
	self.needStop = true
end

function Worker:clearStop()
	self.needStop = false
	self.processor.needStop = false
end

---@param path string?
---@param location_id integer
function Worker:computeLocation(path, location_id)
	self.processor:computeLocation(path, location_id)
end

function Worker:computeChartdiffs()
	self.processor:computeChartdiffs()
end

---@param prefer_preview boolean
---@return boolean completed
function Worker:computeIncompleteChartdiffs(prefer_preview)
	return self.processor:computeIncompleteChartdiffs(prefer_preview)
end

---@param since integer?
---@return boolean completed
function Worker:computeAllDifficulties(since)
	return self.processor:computeAllDifficulties(since)
end

function Worker:computeChartplays()
	self.processor:computeChartplays()
end

---@param since integer?
---@return boolean completed
function Worker:recomputeChartplays(since)
	return self.processor:recomputeChartplays(since)
end

---@return boolean completed
function Worker:computeMissingHits()
	return self.processor:computeMissingHits()
end

---@param path string
---@param base_url string
---@return integer? location_id
---@return string? err
function Worker:importCatalog(path, base_url)
	return RemoteCatalogLoader.import(self.db.db, path, base_url)
end

---@return boolean
function Worker:hasChartfiles()
	return self.processor.chartfilesRepo:hasChartfiles()
end

---@param hashes string[]
---@return string[] hashes Of the given ones that are in the library.
function Worker:getKnownHashes(hashes)
	return self.processor.chartfilesRepo:getKnownHashes(hashes)
end

---@param params rizu.library.ChartviewsRepo.QueryParams
---@return rizu.library.ChartviewsRepo.PackedQueryResult
function Worker:query(params)
	local repo = ChartviewsRepo(self.db.models)
	repo.params = params
	return repo:query()
end

---@param params rizu.library.ChartviewsRepo.QueryParams
---@param chartview rizu.library.IChartviewBase
---@return rizu.library.ChartviewsRepo.PackedQueryResult
function Worker:getViews(params, chartview)
	local repo = ChartviewsRepo(self.db.models)
	repo.params = params
	return repo:getViews(chartview)
end

---@param params rizu.library.ChartviewsRepo.QueryParams
---@param chartviews rizu.library.IChartviewBase[]
---@return (rizu.library.Chartview|false)[]
function Worker:getChartviews(params, chartviews)
	local repo = ChartviewsRepo(self.db.models)
	repo.params = params
	return repo:getChartviews(chartviews)
end

---@param chartdiff_key sea.ChartdiffKey
---@return sea.Chartplay[]
function Worker:getChartplaysForChartdiff(chartdiff_key)
	local repo = ChartsRepo(self.db.models)
	return repo:getChartplaysForChartdiff(chartdiff_key)
end

---@param chartmeta_key sea.ChartmetaKey
---@return sea.Chartplay[]
function Worker:getChartplaysForChartmeta(chartmeta_key)
	local repo = ChartsRepo(self.db.models)
	return repo:getChartplaysForChartmeta(chartmeta_key)
end

---The local player's Rizu rating uses the same overall and per-skillset top 20s as the leaderboard.
---shortcut: plays the last recompute could not play again (chart or replay gone) keep the ratings
---of their time, add a per-play compute version if they must be left out.
---@param repo sea.ChartsRepo
---@param inputmode string?
---@return sea.TotalRating
local function getRizuRating(repo, inputmode)
	local rizu = TotalRating()
	---@type sea.Chartplay[]
	local skillset_plays = {}
	for _, skill in ipairs(TotalRating.skills) do
		for _, cp in ipairs(repo:getBestChartplaysByRating(1, skill.column, TotalRating.avg_count, inputmode)) do
			table.insert(skillset_plays, cp)
		end
	end
	local overall = repo:getBestChartplaysByRating(1, "rating_rizu", TotalRating.avg_count, inputmode)
	if #overall > 0 then
		rizu:calc(overall --[[@as sea.Chartplayview[] ]], skillset_plays)
	end
	return rizu
end

---@return {pp: number, rizu: number}
function Worker:getTotalRatings()
	local repo = ChartsRepo(self.db.models)
	local rizu = getRizuRating(repo)
	local pp = TotalRating()
	pp:calc(repo:getBestChartplaysByRating(1, "rating_pp", 100) --[[@as sea.Chartplayview[] ]])
	return {pp = pp.rating_pp, rizu = rizu.rating_rizu}
end

---@param inputmode string
---@return rizu.api.Scores.LocalProfile
function Worker:getLocalProfile(inputmode)
	local models = self.db.models
	local rating = getRizuRating(ChartsRepo(models), inputmode)
	local stats = models.chartplays_list:select({
		user_id = 1, mode = "mania", chartdiff_inputmode = inputmode,
	}, {
		columns = {"COUNT(*) AS play_count", "COALESCE(SUM(1000.0 * duration / rate), 0) AS play_time"},
	})[1]
	return {
		inputmode = inputmode,
		rating = rating.rating_rizu,
		accuracy = rating.accuracy > 0 and LeaderboardUser.normalizeAccuracy(rating.accuracy) or 0,
		play_count = stats.play_count,
		play_time = stats.play_time,
		skills = {
			speed = rating.rating_speed, stamina = rating.rating_stamina,
			jacks = rating.rating_jacks, technical = rating.rating_technical,
		},
	}
end

local local_profile_sort_columns = {
	overall = "rating_rizu",
	speed = "rating_speed",
	stamina = "rating_stamina",
	jacks = "rating_jacks",
	technical = "rating_technical",
}

---@param inputmode string
---@param sort_key "overall"|"speed"|"stamina"|"jacks"|"technical"
---@param mode "top"|"recent"
---@param page integer?
---@param page_size integer?
---@return {items: sea.Chartplayview[], total: integer, page: integer, page_size: integer, max_page: integer, sort_key: string, column: string}
function Worker:getLocalProfileScores(inputmode, sort_key, mode, page, page_size)
    local repo = ChartsRepo(self.db.models)
    local column = local_profile_sort_columns[sort_key] or "rating_rizu"
    mode = mode == "recent" and "recent" or "top"
    page_size = page_size or 6
    local total
    if mode == "recent" then
        total = repo:getLocalProfileRecentScoresCount(1, inputmode)
    else
        total = repo:getLocalProfileScoresCount(1, inputmode)
    end
    local max_page = math.max(1, math.ceil(total / page_size))
    page = math.max(1, math.min(page or 1, max_page))
    local offset = (page - 1) * page_size
    local items
    if mode == "recent" then
        items = repo:getLocalProfileRecentScores(1, page_size, offset, inputmode)
    else
        items = repo:getLocalProfileScores(1, column, page_size, offset, inputmode)
    end
    return {
        items = items,
        total = total,
        page = page,
        page_size = page_size,
        max_page = max_page,
        sort_key = sort_key,
        column = column,
    }
end

---The local player's plays since a time: how many, the best ratings of the passed ones (nil before the first
---pass), and on how many charts one of them is #1 of the local leaderboard, which is sorted by rating.
---@param since integer Unix time
---@return rizu.api.Scores.SessionStats
function Worker:getSessionStats(since)
	local repo = ChartsRepo(self.db.models)
	local chartplays = repo:getChartplaysSince(1, since)
	local stats = {plays = #chartplays, firsts = 0} ---@type rizu.api.Scores.SessionStats
	local seen = {} ---@type {[string]: true}
	for _, chartplay in ipairs(chartplays) do
		if chartplay.pass then
			stats.best_rating = math.max(stats.best_rating or -math.huge, chartplay.rating)
			stats.best_pp = math.max(stats.best_pp or -math.huge, chartplay.rating_pp)
			stats.best_rizu = math.max(stats.best_rizu or -math.huge, chartplay.rating_rizu)
		end
		local key = chartplay.hash .. ":" .. chartplay.index
		if not seen[key] then
			seen[key] = true
			local first = repo:getChartplaysForChartmeta(chartplay)[1]
			if first and first.created_at >= since then
				stats.firsts = stats.firsts + 1
			end
		end
	end
	return stats
end

---@param ids integer[]
---@param timings integer
---@param subtimings integer
---@return {[integer]: number}
function Worker:getAccuracies(ids, timings, subtimings)
	return ChartplayHitsRepo(self.db.models):getAccuracies(ids, timings, subtimings)
end

return Worker
