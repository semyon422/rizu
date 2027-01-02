local class = require("class")
local thread = require("thread")
local Observable = require("Observable")
local NotesPreview = require("rizu.preview.NotesPreview")
local ScoringSettings = require("rizu.gamemodes.mania.ScoringSettings")
local Timings = require("sea.chart.Timings")
local Judgements = require("rizu.ai_player.Judgements")
local Settings = require("rizu.config.Settings")

---@class rizu.preview.ChartAnalysis.Result
---@field notes rizu.preview.NotesPreview?
---@field difficulty number?
---@field outcome rizu.ai_player.Outcome?

local calculate = thread.future(function(data, mode, rate, model, include_preview, stored)
	local Preview = require("rizu.preview.NotesPreview")
	---@type boolean, rizu.preview.NotesPreview
	local ok, preview = pcall(function()
		return Preview(data, require("chart.core.InputMode")(mode):getColumns())
	end)
	if not ok then return {} end
	local result = {notes = include_preview and preview or nil, difficulty = stored}
	if data == "" or (stored and not model) then return result end
	local notes = preview:playbackNotes(rate)
	if not stored then
		local rated, difficulty = pcall(require("rizu.library.RizuDifficulty").rate, notes, mode)
		if not rated then return result end
		result.difficulty = difficulty
	end
	if model then
		local predicted, outcome = pcall(require("rizu.ai_player.Model").predictNotes, model, notes, result.difficulty)
		if predicted then result.outcome = outcome end
	end
	return result
end)

---@param mods sea.Modifier[]?
---@return boolean?
local function fln3(mods)
	if not mods or #mods == 0 then return false end
	if #mods == 1 and mods[1].id == 19 and mods[1].version == 0 and mods[1].value == 3 then return true end
end

---@param game rizu.game.GameController
---@param chart rizu.library.Chartview
---@return rizu.ai_player.Parameters?
local function playerModel(game, chart)
	local base = game.replayBaseConfigurator
	if not game.library.player_model or chart.chartmeta_mode ~= "mania" or chart.inputmode ~= "4key"
		or chart.chartdiff_inputmode ~= "4key" or base.tap_only or base.columns_order or base.custom then return end
	local keys, settings = Settings.keys.replay_base, game.settings
	if settings:getBoolean(keys.random_columns) or settings:getBoolean(keys.random_sides)
		or settings:getBoolean(keys.mirror_all) or settings:getBoolean(keys.mirror_left)
		or settings:getBoolean(keys.mirror_right) then return end
	local mod = fln3(base.modifiers)
	if mod ~= nil and fln3(chart.modifiers) == mod then return game.library.player_model end
end

---@class rizu.preview.ChartAnalysis
---@operator call: rizu.preview.ChartAnalysis
---@field chart rizu.library.Chartview?
---@field data string?
---@field mode string?
---@field model rizu.ai_player.Parameters?
---@field rate number?
---@field stored number?
---@field future thread.Future?
---@field result rizu.preview.ChartAnalysis.Result?
---@field notes rizu.preview.NotesPreview?
---@field value number?
---@field system string?
---@field text string?
local ChartAnalysis = class()

---@param game rizu.game.GameController
function ChartAnalysis:new(game)
	self.game = game
	self.onChanged = Observable()
	game.settings:subscribeAll(function() self.scoring_dirty = true end)
end

---@private
---@return rizu.library.Chartview?
function ChartAnalysis:getChart()
	local game = self.game
	local selector = game.chartSelector
	local chart = game.previewModel.active and not selector.pending_chartview and selector.chartview or nil
	if chart and (chart.loaded == false or chart.chartmeta_mode and chart.chartmeta_mode ~= "mania"
			or not chart.chartdiff_inputmode) then return nil end
	return chart
end

---@private
---@param chart rizu.library.Chartview?
---@return boolean
function ChartAnalysis:matchesChart(chart)
	return chart == self.chart and (not chart or
		(chart.notes_preview or "") == self.data and chart.chartdiff_inputmode == self.mode)
end

---A score row may carry a difficulty computed at a different rate.
---@return number?
function ChartAnalysis:getStoredDifficulty()
	if self.game.replayBaseConfigurator.rate ~= 1 then return end
	local chart = self:getChart()
	if chart and (chart.rate or 1) == 1 then return chart.rizu_diff end
end

---Selection and rate events can reach the UI before the next update.
---@return rizu.preview.ChartAnalysis.Result?
---@return boolean? pending
function ChartAnalysis:getCurrentResult()
	if self.game.chartSelector.pending_chartview then return nil, true end
	local chart = self:getChart()
	if not chart then return end
	if not self:matchesChart(chart) or self.rate ~= self.game.replayBaseConfigurator.rate or not self.result then
		return nil, true
	end
	return self.result
end

function ChartAnalysis:update()
	local game = self.game
	local chart = self:getChart()
	local rate = game.replayBaseConfigurator.rate
	local model = chart and playerModel(game, chart)
	local stored = self:getStoredDifficulty()
	local changed = not self:matchesChart(chart)
	if changed or rate ~= self.rate or model ~= self.model or stored ~= self.stored then
		if changed then
			self.notes = nil
			self.chart = chart
			self.data = chart and (chart.notes_preview or "")
			self.mode = chart and chart.chartdiff_inputmode
		end
		self.rate, self.model, self.stored = rate, model, stored
		self.ready = love.timer.getTime() + .09
		self.result = stored and self.notes and not model and {difficulty = stored} or nil
		self.stale = self.future ~= nil
		self.value, self.system, self.text = nil, nil, nil
		self.onChanged:send({})
	end

	-- Keep only the latest selection while the pool finishes the previous one.
	local completed = false
	if self.future and self.future.done then
		local result = thread.wait(self.future) --[[@as rizu.preview.ChartAnalysis.Result]]
		self.future = nil
		if not self.stale then
			completed = true
			self.result = result
			if result.notes then self.notes = setmetatable(result.notes, NotesPreview) end
			self.scoring_dirty = true
		end
	end
	if not chart then return end
	if not self.result then
		if not self.future and love.timer.getTime() >= self.ready then
			self.future = calculate(self.data, self.mode, rate, model, not self.notes, stored)
			self.stale = false
		end
		return
	end
	if not self.scoring_dirty then return end
	self.scoring_dirty = false
	local outcome = self.result.outcome
	local old_value, old_system = self.value, self.system
	if outcome then
		local t = chart.chartmeta_timings
		local scoring = ScoringSettings.getAccuracyScoring(game.settings, t and Timings(t.name, t.data), chart.format)
		local value = Judgements.accuracy(outcome, scoring)
		self.value = value and value * (scoring:isNormalscore() and 1000 or 100)
		self.system = scoring:getName()
		self.text = value and scoring:formatAccuracy(value)
	end
	if completed or self.value ~= old_value or self.system ~= old_system then
		self.onChanged:send({})
	end
end

return ChartAnalysis
