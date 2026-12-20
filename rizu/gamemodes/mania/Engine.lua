local ScoreResult = require("rizu.gamemodes.mania.ScoreResult")
local RhythmEngine = require("rizu.engine.RhythmEngine")

local InputEngine = require("rizu.gamemodes.mania.input.InputEngine")
local ActiveInputNotes = require("rizu.gamemodes.mania.input.ActiveInputNotes")

local LogicInfo = require("rizu.gamemodes.mania.logic.LogicInfo")
local LogicEngine = require("rizu.gamemodes.mania.logic.LogicEngine")

local VisualEngine = require("rizu.gamemodes.mania.visual.VisualEngine")

local Scoring = require("rizu.engine.scoring.Scoring")
local ScoreEngine = require("rizu.engine.ScoreEngine")

---@class rizu.gamemodes.mania.Engine : rizu.RhythmEngine
---@operator call: rizu.gamemodes.mania.Engine
local ManiaEngine = RhythmEngine + {}

ManiaEngine.logic_offset = 0

---@param next_time number
function ManiaEngine:updateAutoplay(next_time)
	self.autoplay = self.autoplay or require("rizu.gamemodes.mania.autoplay.AutoplayPlayer")()
	self.autoplay:update(self, next_time)
end

function ManiaEngine:new()
	RhythmEngine.new(self)

	self.logic_info = LogicInfo()

	self.logic_engine = LogicEngine(self.logic_info)

	self.active_input_notes = ActiveInputNotes(self.logic_engine.active_notes)
	self.input_engine = InputEngine(self.active_input_notes)

	self.visual_engine = VisualEngine(self.visual_info)

	self.score_engine = ScoreEngine()
	function self.logic_info.on_note_change(change)
		self.score_engine:receive(change)
	end
end

---@param checkpoint (fun())?
function ManiaEngine:load(checkpoint)
	local chart = self.chart
	self.active_input_notes:setInputMap(chart.inputMode:getInputMap())
	self.logic_engine:load(chart, checkpoint)
	if checkpoint then checkpoint() end
	self.visual_engine:load(chart, nil, checkpoint)
	if checkpoint then checkpoint() end
	self.score_engine:load(self.chartdiff, self.chartmeta.healths, chart)
	self.pause_counter:new()

	self.visual_info.logic_notes = self.logic_engine.linked_to_logic
end

---@return integer hits
---@return integer misses
function ManiaEngine:getHitCounts()
	local base = self.score_engine.scores.base
	return base.hitCount, base.missCount
end

---@return rizu.gamemodes.mania.ScoreResult
function ManiaEngine:getResult()
	return ScoreResult(self)
end

---@return boolean
function ManiaEngine:hasResult()
	local time_engine = self.time_engine
	local base = self.score_engine.scores.base
	local accuracy = self.score_engine.scores.soundsphere.accuracyAdjusted

	return
		not time_engine.wind_up and
		time_engine.time >= self.play_progress.start_time and
		base.hitCount > 0 and
		accuracy > 0 and
		accuracy < math.huge
end

function ManiaEngine:unload()
	RhythmEngine.unload(self)
	self.visual_engine = nil
	self.logic_engine = nil
	self.input_engine = nil
	self.score_engine = nil
end

function ManiaEngine:syncTime()
	RhythmEngine.syncTime(self)
	self.logic_info.time = self:getLogicTime()
end

---Rounded to 1/1024 so that the shifted times stay exact in floating point.
---@param offset number
function ManiaEngine:setInputOffset(offset)
	self.logic_offset = math.floor(offset * 1024) / 1024
end

---@return number
function ManiaEngine:getLogicTime()
	return self.time_engine.time - self.logic_offset
end

function ManiaEngine:updateNotes()
	self.input_engine:update()
	self.logic_engine:update()
	self.score_engine:update(self.logic_info:getTime())
	self.visual_engine:update()
end

---@param pending_resync boolean?
function ManiaEngine:play(pending_resync)
	RhythmEngine.play(self, pending_resync)
	self.input_engine:resume()
end

function ManiaEngine:pause()
	RhythmEngine.pause(self)
	self.input_engine:pause()
end

---@param event rizu.VirtualInputEvent
function ManiaEngine:receive(event)
	self:syncTime()
	local input_note, catched = self.input_engine:receive(event)

	local logic_note = input_note and input_note.logic_note
	if self.auto_key_sound or not logic_note then
		return
	end

	local linked_note = logic_note.linked_note
	if event.value == true and catched then
		self:playSamples(linked_note.startNote.data.sounds)
	elseif event.value == false and linked_note.endNote then
		self:playSamples(linked_note.endNote.data.sounds)
	end
end

---@param timings sea.Timings?
---@param subtimings sea.Subtimings?
---@param healths sea.Healths?
---@param accuracy rizu.engine.scoring.Scoring? Counts the accuracy, judges and score instead of the timings' systems.
function ManiaEngine:setTimings(timings, subtimings, healths, accuracy)
	timings = assert(timings or self.chartmeta.timings)
	self.scoring = Scoring(timings, subtimings)
	self:setTimingValues(self.logic_info.timing_values)
	self.score_engine:createByTimings(timings, subtimings, true, healths)
	if accuracy then
		self.score_engine:rescore(accuracy.timings, accuracy.subtimings)
	end
end

---@param timing_values sea.TimingValues
function ManiaEngine:setTimingValues(timing_values)
	self.logic_info.timing_values = timing_values
	local scoring = self.scoring
	self.logic_info.rules = scoring and scoring.system:getNoteRules(scoring.subtimings, timing_values) or LogicInfo.rules
	self:setNearest(self.input_engine.nearest)
end

---@param rate number
function ManiaEngine:setRate(rate)
	RhythmEngine.setRate(self, rate)
	self.logic_info.rate = rate
end

---@param nearest boolean
function ManiaEngine:setNearest(nearest)
	if self.logic_info.rules ~= LogicInfo.rules then
		nearest = self.scoring:isNearest()
	end
	self.input_engine.nearest = nearest
end

---@param const boolean
function ManiaEngine:setConst(const)
	self.time_engine.const = const
	self.visual_info.const = const
end

---@param column integer
---@return boolean
function ManiaEngine:isColumnPressed(column)
	return self.input_engine:isColumnPressed(column)
end

---@param shortening number
function ManiaEngine:setLongNoteShortening(shortening)
	self.visual_info.shortening = shortening
end

---@param wind_up string
function ManiaEngine:setWindUp(wind_up)
end

return ManiaEngine
