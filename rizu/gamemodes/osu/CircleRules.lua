local Objects = require("chart.format.osu.Objects")
local class = require("class")
local AimDecoder = require("chart.format.osu.AimDecoder")
local Stacking = require("rizu.gamemodes.osu.Stacking")
local Health = require("rizu.gamemodes.osu.Health")
local Spinner = require("rizu.gamemodes.osu.Spinner")
local Tracking = require("rizu.gamemodes.osu.Tracking")
local Sliders = require("rizu.gamemodes.osu.Sliders")
local VirtualInputEvent = require("rizu.input.VirtualInputEvent")

---@class rizu.gamemodes.osu.Judgement
---@field index integer
---@field time number
---@field hit boolean
---@field delta number

---@class rizu.gamemodes.osu.ObjectJudgement: rizu.gamemodes.osu.Judgement
---@field value integer

---@class rizu.gamemodes.osu.CheckpointJudgement: rizu.gamemodes.osu.Judgement
---@field sounds {[1]: string, [2]: number}[]
---@field kind "tick"|"repeat"|"tail"
---@field x number
---@field y number

---@class rizu.gamemodes.osu.ScheduledEvent
---@field index integer
---@field time number
---@field priority number
---@field sounds {[1]: string, [2]: number}[]?
---@field checkpoint chart.osu.SliderCheckpoint?
---@field spinner boolean?
---@field tracking boolean?
---@field finish boolean?

---@class rizu.gamemodes.osu.CircleRules
---@operator call: rizu.gamemodes.osu.CircleRules
---@field chart chart.Chart
---@field objects chart.osu.AimObject[]
---@field states ("hit"|"miss")[]
---@field heads ("hit"|"miss")[]
---@field head_times number[] When each head was resolved.
---@field events rizu.gamemodes.osu.ObjectJudgement[]
---@field checkpoint_events rizu.gamemodes.osu.CheckpointJudgement[]
---@field combo_time number? Chart time of the last combo change.
---@field previous_combo integer?
---@field buttons {[integer]: boolean}
---@field scheduled rizu.gamemodes.osu.ScheduledEvent[]
---@field spinners {[integer]: rizu.gamemodes.osu.Spinner}
---@field sliders {[integer]: rizu.gamemodes.osu.Slider}
local CircleRules = class()

---@param chart chart.Chart
function CircleRules:new(chart)
	assert(AimDecoder.isSupported(chart))
	local data = chart.data ---@type chart.osu.AimData
	self.chart = chart
	self.objects = Objects.get(chart, "osu")
	self.radius = 54.4 - 4.48 * data.circle_size
	local ar = data.approach_rate
	self.preempt = ar < 5 and 1.8 - 0.12 * ar or 1.2 - 0.15 * (ar - 5)
	local od = data.overall_difficulty
	self.window300 = math.floor(80 - 6 * od)
	self.window100 = math.floor(140 - 8 * od)
	self.window50 = math.floor(200 - 10 * od)
	self.window = self.window50 / 1000
	self.multiplier = data.peppy_stars or 1
	self.score, self.combo, self.max_combo = 0, 0, 0
	self.accuracy, self.total_value = 1, 0
	self.counts = {[300] = 0, [100] = 0, [50] = 0, [0] = 0}
	self.states, self.heads, self.head_times = {}, {}, {}
	self.events, self.checkpoint_events = {}, {}
	self.buttons = {}
	self.x, self.y = 256, 192
	self.next_index = 1
	self.hits, self.misses = 0, 0
	self.checkpoint_hits, self.checkpoint_misses = 0, 0
	self.tracking_breaks = 0
	self.spinners = {}
	self.sliders = Sliders.prepare(chart)
	if chart.data.stack_leniency ~= nil then
		chart = Stacking.apply(chart, self.sliders, self.preempt, self.radius)
		self.chart = chart
		self.objects = Objects.get(chart, "osu")
	end
	self.scheduled, self.schedule_index = {}, 1
	for i, object in ipairs(Objects.get(chart, "osu")) do
		---@cast object chart.osu.AimObject
		local deadline = object.time + self.window
		if object.kind == "spinner" then
			self.spinners[i] = Spinner(object, od)
			self.scheduled[#self.scheduled + 1] = {index = i, time = assert(object.end_time), priority = 3, spinner = true}
		else
			self.scheduled[#self.scheduled + 1] = {index = i, time = deadline, priority = 1}
		end
		local slider = self.sliders[i]
		if slider then
			slider.tail_time = Tracking.tailTime(slider.timing)
			local count = math.ceil((slider.tail_time - object.time) / Tracking.step)
			assert(count + #self.scheduled < 250000, "Aim prototype: slider tracking budget exceeded.")
			for tick = 0, count - 1 do
				self.scheduled[#self.scheduled + 1] = {index = i, time = object.time + tick * Tracking.step, priority = 1.5, tracking = true}
			end
			for j, checkpoint in ipairs(slider.timing.checkpoints) do
				if checkpoint.kind == "tail" then
					checkpoint.time = slider.tail_time
					checkpoint.progress = slider.timing:progress(slider.tail_time)
				end
				local samples = assert(object.slider).checkpoint_sounds
				self.scheduled[#self.scheduled + 1] = {index = i, time = checkpoint.time, checkpoint = checkpoint, priority = 2,
					sounds = samples and samples[j] or object.sounds}
			end
			self.scheduled[#self.scheduled + 1] = {index = i, time = math.max(deadline, slider.timing.end_time), finish = true, priority = 3}
		end
	end
	table.sort(self.scheduled, function(a, b)
		if a.time ~= b.time then return a.time < b.time end
		if a.priority ~= b.priority then return a.priority < b.priority end
		return a.index < b.index
	end)
	self.health = Health(self)
	self:advanceHead()
end

---@param hit boolean
---@param time number
function CircleRules:updateCombo(hit, time)
	local combo = hit and self.combo + 1 or 0
	if combo ~= self.combo then
		self.previous_combo, self.combo_time = self.combo, time
	end
	self.combo = combo
	self.max_combo = math.max(self.max_combo, self.combo)
end

---@param slider rizu.gamemodes.osu.Slider
---@param hit boolean
---@param kind "head"|"tick"|"repeat"|"tail"
---@param time number
function CircleRules:sliderPart(slider, hit, kind, time)
	self.health:sliderPart(hit, kind)
	slider.intact = slider.intact and hit
	if hit then
		slider.hits = slider.hits + 1
		self.score = self.score + (kind == "tick" and 10 or 30)
	end
	if hit or kind ~= "tail" then self:updateCombo(hit, time) end
end

---@param index integer
---@param time number
---@param value integer
function CircleRules:judge(index, time, value)
	local hit = value > 0
	self.health:judge(index, value)
	self.states[index] = hit and "hit" or "miss"
	self.events[#self.events + 1] = {index = index, time = time, hit = hit, value = value, delta = time - self.objects[index].time}
	self.score = self.score + value + math.max(0, self.combo - 1) * (value / 25) * self.multiplier
	if not self.sliders[index] or not hit then self:updateCombo(hit, time) end
	self.counts[value] = self.counts[value] + 1
	self.total_value = self.total_value + value
	self.accuracy = self.total_value / (300 * #self.events)
	if hit then self.hits = self.hits + 1 else self.misses = self.misses + 1 end
end

function CircleRules:advanceHead()
	while self.heads[self.next_index] or self.spinners[self.next_index] do self.next_index = self.next_index + 1 end
end

---@param index integer
---@param time number
---@param value integer
function CircleRules:judgeHead(index, time, value)
	local hit = value > 0
	self.heads[index] = hit and "hit" or "miss"
	self.head_times[index] = time
	local slider = self.sliders[index]
	if slider then
		self:sliderPart(slider, hit, "head", time)
	else
		self:judge(index, time, value)
	end
	self:advanceHead()
end

---@param x number
---@param y number
---@param radius number
---@return boolean
function CircleRules:inside(x, y, radius)
	return (self.x - x) ^ 2 + (self.y - y) ^ 2 <= radius ^ 2
end

---@return boolean
function CircleRules:isHeld()
	for _, pressed in pairs(self.buttons) do
		if pressed then return true end
	end
	return false
end

---@param index integer
---@param time number
function CircleRules:checkTracking(index, time)
	local slider = self.sliders[index]
	if not slider.intact or self.heads[index] ~= "hit" or time < slider.timing.start_time or time >= slider.tail_time then return end
	local x, y = slider.path:position(slider.timing:progress(time))
	if not self:isHeld() or not self:inside(x, y, self.radius * 2.4) then
		slider.intact = false
		slider.tracking_broken = true
		self.tracking_breaks = self.tracking_breaks + 1
	end
end

---@param time number
function CircleRules:update(time)
	-- Strict expiry gives all events at the checkpoint timestamp the same ordering,
	-- whether delivered by the UI or ReplayPlayer's pre-input engine updates.
	while self.schedule_index <= #self.scheduled do
		local scheduled = self.scheduled[self.schedule_index]
		if scheduled.time >= time then break end
		self.schedule_index = self.schedule_index + 1
		self.health:update(scheduled.time)
		local i = scheduled.index
		local slider = self.sliders[i]
		local checkpoint = scheduled.checkpoint
		if scheduled.spinner then
			local spinner = self.spinners[i]
			self:judge(i, scheduled.time, spinner:grade())
		elseif scheduled.tracking then
			self:checkTracking(i, scheduled.time)
		elseif checkpoint then
			local x, y = slider.path:position(checkpoint.progress)
			local hit = self:isHeld() and self:inside(x, y, self.radius * 2.4)
			self:sliderPart(slider, hit, checkpoint.kind, scheduled.time)
			self.checkpoint_events[#self.checkpoint_events + 1] = {
				index = i, time = scheduled.time, hit = hit, delta = 0,
				kind = checkpoint.kind, x = x, y = y, sounds = assert(scheduled.sounds),
			}
			if hit then self.checkpoint_hits = self.checkpoint_hits + 1
			else self.checkpoint_misses = self.checkpoint_misses + 1 end
		elseif scheduled.finish then
			local total = 1 + #slider.timing.checkpoints
			local value = 0
			if slider.hits == total then
				value = 300
			elseif slider.hits * 2 >= total then
				value = 100
			elseif slider.hits > 0 then
				value = 50
			end
			self:judge(i, scheduled.time, value)
		elseif not self.heads[i] then
			self:judgeHead(i, scheduled.time, 0)
		end
	end
	self.health:update(time)
end

---@param event rizu.VirtualInputEvent
---@param time number
---@param paused boolean?
---@return integer? hit_index
function CircleRules:receive(event, time, paused)
	self:update(time)
	local held_before = self:isHeld()
	if event.pos then self.x, self.y = event.pos[1], event.pos[2] end
	local was_pressed = self.buttons[event.id]
	if event.value ~= nil then self.buttons[event.id] = event.value == true end
	local held = self:isHeld()
	for i, spinner in pairs(self.spinners) do
		if not self.states[i] then
			if not held_before then spinner:resetSample() end
			local before = spinner.half_turns
			local points = spinner:receive(time, self.x, self.y, held, not not (paused or event.column == 2))
			self.score = self.score + points
			if spinner.half_turns > before then
				self.health:increase(points == 1100 and 2 or 1.7)
			end
		end
	end
	if not paused and event.column ~= 2 then
		for i in pairs(self.sliders) do self:checkTracking(i, time) end
	end
	if event.value == nil then return end
	if paused or event.column == 2 or event.value ~= true or was_pressed then return end
	-- Note lock concerns heads, not already-started slider bodies.
	local i = self.next_index
	local object = self.objects[i]
	if not object or time < object.time - self.preempt then return end
	if not self:inside(object.x, object.y, self.radius) then return end
	local delta = math.abs(time - object.time)
	local value = 300
	-- Remove floating-point noise at exact millisecond boundaries.
	local ms = math.floor(delta * 1000 + 1e-7)
	if ms >= 400 then return end
	if ms >= self.window50 then
		value = 0
	elseif ms >= self.window100 then
		value = 50
	elseif ms >= self.window300 then
		value = 100
	end
	self:judgeHead(i, time, value)
	if value > 0 then return i end
end

---@param chart chart.Chart
---@param stacking boolean? False when chart already contains runtime offsets.
---@return rizu.ReplayFrame[]
function CircleRules.autoplay(chart, stacking)
	local data = chart.data ---@type chart.osu.AimData
	local sliders = Sliders.prepare(chart)
	if stacking ~= false and chart.data.stack_leniency ~= nil then
		local ar = data.approach_rate
		local preempt = ar < 5 and 1.8 - 0.12 * ar or 1.2 - 0.15 * (ar - 5)
		chart = Stacking.apply(chart, sliders, preempt, 54.4 - 4.48 * chart.data.circle_size)
	end
	---@type {time: number, event: rizu.VirtualInputEvent, order: integer}[]
	local frames = {}
	---@param time number
	---@param event rizu.VirtualInputEvent
	local function add(time, event)
		assert(#frames < 2000000, "Aim prototype: autoplay frame budget exceeded.")
		frames[#frames + 1] = {time = time, event = event, order = #frames + 1}
	end
	for i, object in ipairs(Objects.get(chart, "osu")) do
		---@cast object chart.osu.AimObject
		-- An alternating head key avoids suppressing a fresh press while a slider is held.
		local id = (i - 1) % 2 + 1
		if object.kind == "spinner" then
			local duration = assert(object.end_time) - object.time
			local count = math.ceil(duration * 120)
			assert(count < 2000000, "Aim prototype: autoplay duration budget exceeded.")
			add(object.time, VirtualInputEvent(id, true, 1, {Spinner.center_x + 100, Spinner.center_y}))
			for sample = 1, count do
				local elapsed = duration * sample / count
				local angle = elapsed * 4 * 2 * math.pi
				add(object.time + elapsed, VirtualInputEvent(0, nil, 1,
					{Spinner.center_x + 100 * math.cos(angle), Spinner.center_y + 100 * math.sin(angle)}))
			end
			add(assert(object.end_time) + 1e-7, VirtualInputEvent(id, false, 1))
			goto continue
		end
		add(object.time, VirtualInputEvent(id, true, 1, {object.x, object.y}))
		local slider = sliders[i]
		if slider then
			local timing = slider.timing
			local count = math.ceil((timing.end_time - object.time) * 120)
			assert(count < 2000000, "Aim prototype: autoplay duration budget exceeded.")
			for sample = 1, count - 1 do
				local time = object.time + sample / 120
				local x, y = slider.path:position(timing:progress(time))
				add(time, VirtualInputEvent(0, nil, 1, {x, y}))
			end
			for _, checkpoint in ipairs(timing.checkpoints) do
				local x, y = slider.path:position(checkpoint.progress)
				add(checkpoint.time, VirtualInputEvent(0, nil, 1, {x, y}))
			end
			add(timing.end_time + 1e-7, VirtualInputEvent(id, false, 1))
		else
			add(object.time, VirtualInputEvent(id, false, 1))
		end
		::continue::
	end
	table.sort(frames, function(a, b)
		if a.time ~= b.time then return a.time < b.time end
		return a.order < b.order
	end)
	return frames
end

return CircleRules
