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
	local chart = {notes_preview = SphPreview:encode(lines), chartmeta_mode = "mania",
		inputmode = "4key", chartdiff_inputmode = "4key", format = "stepmania"}
	local rates = {} ---@type number[]
	for i = 1, 24 do rates[i] = .04 end
	local model = require("rizu.ai_player.Fit").fit({{
		x = require("rizu.ai_player.Features")(Model.notes(chart.notes_preview, 1)),
		stamp = 1, family = 1, outcome = {rates = {heads = rates, sphere = {.021}}, n = 80, m = 0},
	}}, {loss = "raw", days = 180, ridge = .02})
	local library = {player_model = assert(Model.decode(json.encode(model)))}
	local base = {rate = 1, tap_only = false}
	local keys = require("rizu.config.Settings").keys
	local system = "osuod"
	local auto = false
	local game = {
		library = library, replayBaseConfigurator = base, chartSelector = {chartview = chart},
		timeRateModel = {onChanged = function() end},
		settings = {
			getBoolean = function(_, k) return auto and (k == keys.replay_base.auto_accuracy or k == keys.replay_base.auto_timings) end,
			getChoice = function() return system end,
			getNumber = function(_, k) return k == keys.accuracy.osu_score_version and 2 or 8.5 end,
		},
	}
	local api = Play(game --[[@as rizu.game.GameController]])
	local deadline = love.timer.getTime() + 5
	local function waitPrediction()
		local value ---@type number?
		repeat
			thread.update()
			value = api:getPredictedAccuracy()
			love.timer.sleep(.005)
		until value or love.timer.getTime() > deadline
		return value
	end
	t:assert(math.abs(assert(waitPrediction()) - 96) < 1e-8)
	auto = true
	local _, name, text = api:getPredictedAccuracy()
	t:eq(name, "Etterna J4")
	t:eq(text, "85.00%")
	auto, system = false, "sphere"
	local ms, _, formatted = api:getPredictedAccuracy()
	t:assert(math.abs(assert(ms) - 21) < 1e-8)
	t:eq(formatted, "21.00ms")
	auto = true
	base.rate = 1.1
	t:eq(api:getPredictedAccuracy(), nil)
	for _, row in ipairs(model.models.heads.coef) do row[1] = 0 end
	library.player_model = assert(Model.decode(json.encode(model)))
	t:eq(waitPrediction(), 100)
	base.tap_only = true
	t:eq(api:getPredictedAccuracy(), nil)
end

return test
