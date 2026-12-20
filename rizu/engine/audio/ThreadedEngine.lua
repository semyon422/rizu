local ChartAudio = require("rizu.engine.audio.ChartAudio")
local Engine = require("rizu.engine.audio.Engine")
local Playback = require("rizu.engine.audio.Playback")

---@class rizu.engine.audio.ThreadedEngine: rizu.audio.Engine
---@field sent {[string]: string}
---@field resources {[string]: string}?
---@operator call: rizu.engine.audio.ThreadedEngine
local ThreadedEngine = Engine + {}

---@param chart chart.Chart
---@param resources {[string]: string}?
---@param auto_key_sound boolean?
---@param checkpoint (fun())?
function ThreadedEngine:load(chart, resources, auto_key_sound, checkpoint)
	local chart_audio = ChartAudio()
	chart_audio:load(chart, auto_key_sound, checkpoint)
	self.chart_audio = chart_audio
	resources = resources or {}
	self.resources = resources
	self.sent = {}
	-- ResourceLoader resolves names lazily through a metatable that cannot cross threads.
	if chart.resources then
		for kind, paths in chart.resources:iter() do
			if kind == "sound" then
				self.sent[paths[1]] = resources[paths[1]]
				if checkpoint then checkpoint() end
			end
		end
	end
	for name in pairs(chart_audio.keysounds) do
		self.sent[name] = resources[name]
		if checkpoint then checkpoint() end
	end
	for i, sound in ipairs(chart_audio.sounds) do
		self.sent[sound.name] = resources[sound.name]
		if checkpoint and i % 256 == 0 then checkpoint() end
	end
	Playback.generation = Playback.generation + 1
	self.generation = Playback.generation
	self.serial = 0
	Playback.send({
		op = "load", generation = self.generation, sounds = chart_audio.sounds,
		mode = self.mode, resources = self.sent, sample_names = chart_audio.keysounds,
	})
	while Playback.thread do
		Playback.poll()
		local state = Playback.state
		if state and state.generation >= self.generation then return end
		if checkpoint then checkpoint() end
		love.timer.sleep(0.001)
	end
end

function ThreadedEngine:unload()
	if self.generation then
		Playback.send({op = "unload", generation = self.generation})
		self.generation = nil
	end
	self.sent = {}
	Engine.unload(self)
end

function ThreadedEngine:update()
	Playback.poll()
end

function ThreadedEngine:play()
	Playback.send({op = "play", generation = self.generation})
end

function ThreadedEngine:pause()
	Playback.send({op = "pause", generation = self.generation})
end

function ThreadedEngine:setRate(rate)
	Playback.send({op = "rate", generation = self.generation, rate = rate})
end

function ThreadedEngine:setVolume(music, keysounds)
	Playback.send({op = "volume", generation = self.generation, music = music, keysounds = keysounds})
end

function ThreadedEngine:setOffset(offset)
	self.offset = offset
	Playback.send({op = "offset", generation = self.generation, offset = offset})
end

function ThreadedEngine:setPosition(position)
	self.serial = (self.serial or 0) + 1
	Playback.send({op = "seek", generation = self.generation, position = position, serial = self.serial})
end

function ThreadedEngine:getPosition()
	local state = Playback.state
	if not state or state.generation ~= self.generation or state.serial ~= self.serial or not state.playing or not state.has_music then
		return nil
	end
	return state.position + (love.timer.getTime() - state.timestamp) * state.rate
end

function ThreadedEngine:playSample(name, volume, offset)
	if not self.resources then return end
	---@type string?
	local data
	if not self.sent[name] then
		data = self.resources[name]
		if not data then return end
		self.sent[name] = data
	end
	Playback.send({op = "sample", generation = self.generation, name = name, data = data, volume = volume, offset = offset})
end

return ThreadedEngine
