local J = require("rizu.ai_player.Judgements")
local Model = require("rizu.ai_player.Model")
local Fit = require("rizu.ai_player.Fit")
local Scoring = require("rizu.engine.scoring.Scoring")
local Timings = require("sea.chart.Timings")
local Subtimings = require("sea.chart.Subtimings")
local json = require("json")

local test = {}

---@param t testing.T
function test.native_hold_decisions(t)
	local notes = {} ---@type rizu.ai_player.Note[]
	local events = {} ---@type rizu.LogicNoteChange[]
	for i = 1, 10 do
		notes[i] = {column = 1, time = i}
		events[i] = {index = i, column = "key1", type = "tap", time = i, delta_time = 0,
			old_state = "clear", new_state = "passed"}
	end
	notes[10].end_time = 11
	events[10].type, events[10].new_state = "hold", "startPassedPressed"
	events[11] = {index = 10, column = "key1", type = "hold", time = 10.7, delta_time = -.3,
		old_state = "startPassedPressed", new_state = "endMissed"}
	local hits = {notes_count = 10, inputmode = "4key", events = events}
	local o = J.measure(notes, hits, 11, .018)
	t:eq(o.rates.drops[1], 1)
	t:eq(o.rates.tails[#o.rates.tails], 1)
	t:eq(J.wife(o, 4), .775)
	t:eq(J.accuracy(o, Scoring(Timings("sphere"))), .018)
	local x = {} ---@type number[]
	for i = 1, 54 do x[i] = 0 end
	local model = Fit.fit({{x = x, family = 1, stamp = 0, outcome = o}}, {loss = "log", days = 180, ridge = .02})
	local prediction = Model.predict(assert(Model.decode(json.encode(model))), x, 10, 1)
	for _, scoring in ipairs({
		Scoring(Timings("osuod", 8.5)), Scoring(Timings("osuod", 8.5), Subtimings("scorev", 2)),
		Scoring(Timings("quaver")), Scoring(Timings("iidx")), Scoring(Timings("bmsrank", 3)),
		Scoring(Timings("etternaj", 4)),
	}) do
		local systems = assert(scoring:createScoreSystems())
		local score = systems[#systems]
		score:load({notes_count = 10, judges_count = 11, inputmode = "4key"})
		for _, e in ipairs(events) do score:receive(e) end
		local expected = (score --[[@as rizu.IAccuracySource]]):getAccuracy()
		t:assert(math.abs(assert(J.accuracy(prediction, scoring)) - expected) < 1e-8, scoring:getName())
	end
	model.models.tails = nil
	t:eq(Model.decode(json.encode(model)), nil)
end

---@param t testing.T
function test.v2_windows_and_miss(t)
	local notes = {} ---@type rizu.ai_player.Note[]
	local events = {} ---@type rizu.LogicNoteChange[]
	for i, dt in ipairs({-.0155, .0385, .0715, -.1015, .1255, 0}) do
		notes[i] = {time = i, column = 2}
		events[i] = {index = i, type = "tap", column = "key2", old_state = "clear",
			new_state = i == 6 and "missed" or "passed", time = i, delta_time = dt}
	end
	local o = J.measure(notes, {notes_count = 6, inputmode = "4key", events = events}, 6)
	t:assert(math.abs(J.v2(o, 8.5) - 955 / (6 * 305)) < 1e-8)
	t:assert(J.v2(o, 10) < J.v2(o, 8.5))
	t:eq(o.rates.heads[#o.rates.heads], 1 / 6)
end

return test
