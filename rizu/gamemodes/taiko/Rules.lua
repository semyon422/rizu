local NativeNoteTypes = require("chart.model.NativeNoteTypes")
local Objects = require("chart.format.osu.Objects")
local IHealthsSource = require("rizu.engine.ScoreEngine.IHealthsSource")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

---@class rizu.gamemodes.taiko.State
---@field result "hit"|"miss"|"single"|"double"?
---@field count integer
---@field preempt number
---@field beat_duration number
---@field visible_from number
---@field first_time number?
---@field first_id integer?
---@field last_color string?
---@field invalid_time number?
---@field last_tick integer?
---@field points integer?
---@field health_gain number?

---@class rizu.gamemodes.taiko.Judgement
---@field index integer
---@field time number
---@field result string

---@class rizu.gamemodes.taiko.Rules : rizu.IHealthsSource
---@operator call: rizu.gamemodes.taiko.Rules
---@field chart chart.Chart
---@field objects chart.osu.TaikoObject[]
---@field states rizu.gamemodes.taiko.State[]
---@field buttons {[integer]: boolean}
---@field events rizu.gamemodes.taiko.Judgement[]
---@field sounds integer[] Object indices, one per successful action.
---@field note_hits {index: integer, time: number}[]
---@field health number
local Rules = IHealthsSource + {}
local HP_SCALE = 0.06 / 200
Rules.second_window = 0.03
local BASE_PREEMPT = 1.5

---@param chart chart.Chart
function Rules:new(chart)
	self.chart = chart
	self.objects = {}
	---@type number
	local od = chart.data.overall_difficulty
	self.great_window = math.floor(50 - 3 * od) / 1000
	self.good_window = math.floor(80 - (od - 5) * (od < 5 and 8 or 6)) / 1000
	self.window = math.floor(95 - (od - 5) * (od < 5 and 8 or 5)) / 1000
	self.score, self.combo, self.accuracy = 0, 0, 0
	self.judged, self.earned = 0, 0
	self.last_gain, self.gain_time = 0, -math.huge
	self.buttons, self.states, self.events, self.sounds = {}, {}, {}, {}
	self.note_hits, self.health = {}, 0
	self.hits, self.misses, self.doubles, self.singles = 0, 0, 0, 0
	self.first_index, self.timing_index = 1, 1
	local note_count = 0
	for _, note in chart.notes:iter() do
		if NativeNoteTypes[note.type] == "taiko" then
			local i = #self.objects + 1
			local object = note.data --[[@as chart.osu.TaikoObject]]
			self.objects[i] = object
			local preempt = BASE_PREEMPT / note.visualPoint.localSpeed
			local beat = note:getBeatDuration()
			self.states[i] = {count = 0, preempt = preempt, visible_from = note:getTime() - preempt,
				beat_duration = beat > 0 and beat < math.huge and beat or 0.5}
			if object.kind == "note" then
				note_count = (note_count + 1) --[[@as integer]]
			end
		end
	end
	local hp = chart.data.hp_drain_rate or 5
	local gauge_factor = hp < 5 and 0.5 + 0.05 * hp or 0.75 + 0.046 * (hp - 5)
	self.health_great = 1 / (math.max(1, note_count) * gauge_factor)
	self.health_good = self.health_great * (2.2 + 15.4 * math.max(0, 1 - hp / 5)) / 6
	self.health_miss = (hp < 5 and 6 + 3.8 * hp or 25 + 3 * (hp - 5)) * HP_SCALE
	self.spinner_miss = (hp < 5 and 4 + 2.2 * hp or 15 + 2.6 * (hp - 5)) * HP_SCALE
	-- A slower note can enter the lane before an earlier, faster note.
	for i = #self.states - 1, 1, -1 do
		local state = self.states[i]
		state.visible_from = math.min(state.visible_from, self.states[i + 1].visible_from)
	end
end

---@return number
function Rules:getHealths()
	return self.health
end

---@return number
function Rules:getMaxHealths()
	return 1
end

---@return boolean
function Rules:isPassed()
	return self.health > 0.5
end

---@return boolean
function Rules:isFailed()
	return #self.events == #self.objects and not self:isPassed()
end

---@param points integer
---@param time number
function Rules:addScore(points, time)
	self.score = self.score + points
	self.last_gain = self.gain_time == time and self.last_gain + points or points
	self.gain_time = time
end

---@param base integer
---@param kiai boolean
---@return integer
function Rules:points(base, kiai)
	local step = math.floor(math.min(self.combo, 100) / 10)
	local value = base + math.floor(base / 35) * 2 * ((self.chart.data.peppy_stars or 0) + 1) * step
	return kiai and math.floor(value * 1.2) or value
end

---@param index integer
---@param time number
---@param result "hit"|"miss"|"single"|"double"
function Rules:finish(index, time, result)
	local state = self.states[index]
	assert(not state.result)
	state.result = result
	if result == "miss" and self.objects[index].kind == "note" then
		self.health = math.max(0, self.health - self.health_miss)
		self.combo = 0
		self.judged = self.judged + 1
		self.accuracy = self.earned / self.judged
	elseif result == "miss" and self.objects[index].kind == "spinner" then
		self.health = math.max(0, self.health - self.spinner_miss)
	end
	self.events[#self.events + 1] = {index = index, time = time, result = result}
	if result == "miss" then self.misses = self.misses + 1 else self.hits = self.hits + 1 end
	if result == "single" then self.singles = self.singles + 1 end
	if result == "double" then self.doubles = self.doubles + 1 end
end

---@param time number
function Rules:update(time)
	while self.objects[self.timing_index + 1] and self.objects[self.timing_index + 1].time <= time do
		self.timing_index = self.timing_index + 1
	end
	-- Resolve deadlines chronologically, not according to source interval lengths.
	while true do
		---@type integer?
		local due
		local deadline = math.huge
		for i = self.first_index, #self.objects do
			local object, state = self.objects[i], self.states[i]
			if object.time > time + self.window then break end
			if not state.result then
				local ending = object.end_time + (object.tick_interval or 0)
				if object.kind == "note" then
					ending = state.first_time and state.first_time + self.second_window or object.time + self.window
				end
				if ending < time and ending < deadline then due, deadline = i, ending end
			end
		end
		if not due then break end
		local state = self.states[due]
		self:finish(due, deadline, state.first_time and "single" or "miss")
	end
	while self.states[self.first_index] and self.states[self.first_index].result do
		self.first_index = self.first_index + 1
	end
end

---@param id integer
---@return "don"|"kat"
local function color(id)
	return id <= 2 and "don" or "kat"
end

---@param event rizu.VirtualInputEvent
---@param time number
---@param paused boolean?
function Rules:receive(event, time, paused)
	self:update(time)
	assert(event.id >= 1 and event.id <= 4 and type(event.value) == "boolean", "Invalid Taiko action.")
	local held = self.buttons[event.id]
	self.buttons[event.id] = event.value == true
	if paused or event.column == 2 or not event.value or held then return end
	local hit_color = color(event.id)
	-- Pending second hands take priority, followed by ordinary notes, then intervals.
	for i = self.first_index, #self.objects do
		local object, state = self.objects[i], self.states[i]
		if object.time > time + self.window then break end
		if not state.result and state.first_time and time >= state.first_time and time < state.first_time + self.second_window
			and object.color == hit_color and event.id ~= state.first_id and self.buttons[state.first_id] then
			self.sounds[#self.sounds + 1] = i
			self:addScore(assert(state.points), time)
			-- Stable judges simultaneous hands once, but reapplies HP for a later second strike.
			if time > state.first_time then
				self.health = math.min(1, self.health + assert(state.health_gain))
			end
			self:finish(i, time, "double")
			return
		end
	end
	for i = self.first_index, #self.objects do
		local object, state = self.objects[i], self.states[i]
		if object.time > time + self.window then break end
		if object.kind == "note" and not state.result and not state.first_time and math.abs(time - object.time) <= self.window then
			if object.color ~= hit_color or time <= object.time - self.good_window or time >= object.time + self.good_window then
				self:finish(i, time, "miss")
				return
			end
			local great = time > object.time - self.great_window and time < object.time + self.great_window
			state.points = self:points(great and 300 or 150, object.kiai)
			self:addScore(state.points, time)
			self.combo = self.combo + 1
			self.judged = self.judged + 1
			self.earned = self.earned + (great and 1 or 0.5)
			self.accuracy = self.earned / self.judged
			state.health_gain = great and self.health_great or self.health_good
			self.health = math.min(1, self.health + state.health_gain)
			self.note_hits[#self.note_hits + 1] = {index = i, time = time}
			self.sounds[#self.sounds + 1] = i
			if object.big then
				state.first_time, state.first_id = time, event.id
			else
				self:finish(i, time, "hit")
			end
			return
		end
	end
	for i = self.first_index, #self.objects do
		local object, state = self.objects[i], self.states[i]
		if object.time > time then break end
		if object.kind ~= "note" and not state.result and time <= object.end_time + (object.tick_interval or 0) then
			if object.kind == "spinner" then
				if state.invalid_time and time < state.invalid_time + 0.03 then return end
				if state.last_color == hit_color then
					state.invalid_time = time
					return
				end
				self:addScore(300, time)
				if state.count + 1 == object.target then
					self:addScore(2 * self:points(300, object.kiai), time)
				end
			else
				local interval = object.tick_interval
				if interval then
					local tick = math.floor((time - object.time) / interval + 0.5)
					if tick >= object.target or tick <= (state.last_tick or -1) then return end
					state.last_tick = tick
				end
				self.health = math.min(1, self.health + 0.0001 * HP_SCALE)
				local value = object.kiai and 360 or 300
				self:addScore(object.big and 2 * math.floor(value * 1.2) or value, time)
			end
			state.last_color, state.count = hit_color, state.count + 1
			self.sounds[#self.sounds + 1] = i
			if state.count >= object.target then self:finish(i, time, "hit") end
			return
		end
	end
end

---@param chart chart.Chart
---@return rizu.ReplayFrame[]
function Rules.autoplay(chart)
	---@type {time: number, id: integer, pressed: boolean, order: integer}[]
	local actions = {}
	---@param time number
	---@param id integer
	---@param pressed boolean
	local function add(time, id, pressed)
		actions[#actions + 1] = {time = time, id = id, pressed = pressed, order = #actions + 1}
	end
	---@type chart.osu.TaikoObject[]
	local objects = Objects.get(chart, "taiko")
	for _, object in ipairs(objects) do
		if object.kind == "note" then
			local id = object.color == "don" and 1 or 3
			add(object.time, id, true)
			if object.big then add(object.time, id + 1, true) end
			add(object.time, id, false)
			if object.big then add(object.time, id + 1, false) end
		else
			for j = 1, object.target do
				local offset = object.tick_interval and (j - 1) * object.tick_interval
					or (object.end_time - object.time) * (j - 0.5) / object.target
				local time = object.time + offset
				local id = j % 2 == 1 and 1 or 3
				add(time, id, true); add(time, id, false)
			end
		end
	end
	table.sort(actions, function(a, b)
		if a.time ~= b.time then return a.time < b.time end
		return a.order < b.order
	end)
	---@type rizu.ReplayFrame[]
	local frames = {}
	for _, action in ipairs(actions) do
		frames[#frames + 1] = {time = action.time, event = VirtualInputEvent(action.id, action.pressed, 1)}
	end
	return frames
end

return Rules
