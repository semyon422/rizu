local Play = require("rizu.api.Play")
local Model = require("rizu.ai_player.Model")
local SphPreview = require("chart.format.sph.SphPreview")
local thread = require("thread")
local json = require("json")

local test = {}

---@param t testing.T
function test.prediction(t)
	local lines = {} ---@type table[]
	for i = 1, 80 do lines[i] = {offset = i * .1, notes = {[1 + i % 4] = true}} end
	local function newChart()
		return {notes_preview = SphPreview:encode(lines), chartmeta_mode = "mania",
			inputmode = "4key", chartdiff_inputmode = "4key", format = "stepmania"}
	end
	local chart = newChart()
	local rates = {} ---@type number[]
	for i = 1, 24 do rates[i] = .04 end
	local model = require("rizu.ai_player.Fit").fit({{
		x = require("rizu.ai_player.Features")(Model.notes(chart.notes_preview, 1, "4key"), "4key"),
		stamp = 1, family = 1, outcome = {rates = {heads = rates, sphere = {.021}}, n = 80, m = 0},
	}}, {loss = "raw", days = 180, ridge = .02})
	local library = {player_models = {["4key"] = assert(Model.decode(json.encode(model)))}}
	local base = {rate = 1, tap_only = false}
	local keys = require("rizu.config.Settings").keys
	local system = "osuod"
	local auto = false
	local dirty ---@type fun()
	local game = {
		previewModel = {active = true},
		library = library, replayBaseConfigurator = base, chartSelector = {chartview = chart},
		timeRateModel = {onChanged = function() end},
		settings = {
			subscribeAll = function(_, f) dirty = f end,
			getBoolean = function(_, k) return auto and (k == keys.replay_base.auto_accuracy or k == keys.replay_base.auto_timings) end,
			getChoice = function() return system end,
			getNumber = function(_, k) return k == keys.accuracy.osu_score_version and 2 or 8.5 end,
		},
	}
	local analysis = require("rizu.preview.ChartAnalysis")(game --[[@as rizu.game.GameController]])
	game.chartAnalysis = analysis
	local api = Play(game --[[@as rizu.game.GameController]])
	local deadline = love.timer.getTime() + 5
	local function waitPrediction()
		local value ---@type number?
		repeat
			thread.update()
			analysis:update()
			value = api:getPredictedAccuracy()
			love.timer.sleep(.005)
		until value or love.timer.getTime() > deadline
		return value
	end
	chart.rizu_diff = 23.75
	local stored, pending_rating = api:getRateDifficulty()
	t:eq(stored, 23.75)
	t:assert(not pending_rating)
	t:assert(math.abs(assert(waitPrediction()) - 96) < 1e-8)
	t:eq(assert(analysis.result).difficulty, 23.75)
	t:assert(analysis.notes)
	chart = newChart()
	game.chartSelector.chartview = chart
	local before, selected = api:getRateDifficulty()
	t:eq(before, nil)
	t:assert(selected)
	game.chartSelector.pending_chartview = {loaded = false}
	analysis:update()
	local _, loading = api:getRateDifficulty()
	t:assert(loading)
	game.chartSelector.pending_chartview = nil
	chart = newChart()
	game.chartSelector.chartview = chart
	t:assert(waitPrediction())
	chart.inputmode, chart.chartdiff_inputmode = "7key", "7key"
	analysis:update()
	t:eq(analysis.model, nil)
	t:eq(api:getPredictedAccuracy(), nil)
	library.player_models["7key"] = assert(Model.decode(json.encode(model)))
	t:assert(waitPrediction())
	t:eq(analysis.model, library.player_models["7key"])
	base.modifiers = {{id = 19, version = 0, value = 3}}
	analysis:update()
	t:eq(api:getPredictedAccuracy(), nil)
	chart.modifiers = {{id = 19, version = 0, value = 3}}
	t:assert(waitPrediction())
	base.modifiers, chart.modifiers = nil, nil
	chart.inputmode, chart.chartdiff_inputmode = "4key", "4key"
	t:assert(waitPrediction())
	local notes = assert(analysis.notes)
	t:eq(notes:getBeatAtTime(notes.timing_vertices[1].time), 0)
	local data = chart.notes_preview ---@type string
	chart.notes_preview = "replacing preview"
	t:eq(api:getPredictedAccuracy(), nil)
	local _, replacing = api:getRateDifficulty()
	t:assert(replacing)
	chart.notes_preview = data
	local result = analysis.result
	auto = true
	dirty()
	analysis:update()
	local _, name, text = api:getPredictedAccuracy()
	t:eq(analysis.result, result)
	t:eq(name, "Etterna J4")
	t:eq(text, "85.00%")
	auto, system = false, "sphere"
	dirty()
	analysis:update()
	local ms, _, formatted = api:getPredictedAccuracy()
	t:assert(math.abs(assert(ms) - 21) < 1e-8)
	t:eq(formatted, "21.00ms")
	auto = true
	base.rate = 1.2
	local _, changing = api:getRateDifficulty()
	t:assert(changing)
	analysis:update()
	analysis.ready = 0
	analysis:update()
	local pending = assert(analysis.future)
	base.rate = 1.1
	analysis:update()
	t:eq(analysis.future, pending)
	local _, calculating = api:getRateDifficulty()
	t:assert(calculating)
	t:eq(api:getPredictedAccuracy(), nil)
	for _, row in ipairs(model.models.heads.coef) do row[1] = 0 end
	library.player_models["4key"] = assert(Model.decode(json.encode(model)))
	t:eq(waitPrediction(), 100)
	t:eq(analysis.notes, notes)
	local rating = require("rizu.library.RizuDifficulty").rate(notes:playbackNotes(1.1), "4key")
	t:eq(api:getRateDifficulty(), rating)
	base.tap_only = true
	base.rate = 1
	chart.rizu_diff, chart.rate = 18.5, 1.1
	local _, mismatched = api:getRateDifficulty()
	t:assert(mismatched)
	chart.rate = 1
	t:eq(api:getRateDifficulty(), 18.5)
	analysis:update()
	analysis.ready = 0
	analysis:update()
	t:eq(api:getPredictedAccuracy(), nil)
	t:eq(analysis.notes, notes)
	t:eq(analysis.future, nil)
	t:eq(assert(analysis.result).difficulty, 18.5)
	chart.rizu_diff = nil
	chart.notes_preview = "bad"
	analysis:update()
	analysis.ready = 0
	repeat
		thread.update()
		analysis:update()
		love.timer.sleep(.005)
	until analysis.result or love.timer.getTime() > deadline
	t:assert(analysis.result)
	t:eq(analysis.notes, nil)
	local failed, waiting = api:getRateDifficulty()
	t:eq(failed, nil)
	t:assert(not waiting)
end

return test
