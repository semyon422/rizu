require("pkg_config")
require("love.timer")

local bass = require("bass")
local Engine = require("rizu.engine.audio.Engine")
local ChartAudio = require("rizu.engine.audio.ChartAudio")
local OutputConfig = require("rizu.engine.audio.OutputConfig")

---@alias rizu.engine.audio.PlaybackWorker.Command
---| {op: "stop"}
---| {op: "load", generation: integer, sounds: rizu.ChartAudioSound[], resources: {[string]: string}, mode: {primary: string, secondary: string}}
---| {op: "play"|"pause"|"unload", generation: integer}
---| {op: "seek", generation: integer, position: number}
---| {op: "rate", generation: integer, rate: number}
---| {op: "sample", generation: integer, name: string, volume: number?}

---@class rizu.engine.audio.PlaybackWorker.Snapshot
---@field generation integer
---@field playing boolean
---@field position number
---@field timestamp number
---@field rate number
---@field status rizu.audio.OutputRuntimeStatus?
---@field error string?

---@type love.Channel, love.Channel, rizu.audio.OutputConfigData
local commands, snapshots, config = ...
local engine = Engine()
local playing = false
local generation = -1
local rate = 1

local function publish()
	local status = OutputConfig.getRuntimeStatus()
	snapshots:clear()
	snapshots:push({
		generation = generation,
		playing = playing,
		position = engine:getPosition(),
		timestamp = love.timer.getTime(),
		rate = rate,
		status = status,
	})
end

---@param command rizu.engine.audio.PlaybackWorker.Command
local function handle(command)
	if command.op == "load" then
		if command.generation <= generation then return end
		engine:unload()
		playing = false
		generation = command.generation
		local chart_audio = ChartAudio()
		chart_audio.sounds = command.sounds
		engine:setAudioMode(command.mode)
		engine:loadPrepared(chart_audio, command.resources)
		rate = 1
	elseif command.op == "stop" or command.generation ~= generation or not engine.chart_audio then
		return
	elseif command.op == "unload" then
		engine:unload()
		OutputConfig.setRuntimeStatus(nil)
		playing = false
	elseif command.op == "play" then
		engine:play()
		playing = true
	elseif command.op == "pause" then
		engine:pause()
		playing = false
	elseif command.op == "seek" then
		engine:setPosition(command.position)
	elseif command.op == "rate" then
		rate = command.rate
		engine:setRate(rate)
	elseif command.op == "sample" then
		engine:playSample(command.name, command.volume)
	end
end

local function run()
	if not bass.initNoSound() then
		return "Could not initialize the audio worker's BASS device"
	end
	OutputConfig.set(config)
	engine:setEnabled(true)
	while true do
		local status = OutputConfig.getRuntimeStatus()
		---@type rizu.engine.audio.PlaybackWorker.Command?
		local command
		if playing and status then
			command = commands:demand(math.max(0.001, status.period_ms / 2000))
		else
			command = commands:demand()
		end
		if command then
			if command.op == "stop" then return end
			handle(command)
		end
		if playing then
			engine:update()
		end
		publish()
	end
end

local ok, err = pcall(run)
local released, release_error = pcall(engine.unload, engine)
if not ok or err or not released then
	snapshots:clear()
	snapshots:push({error = tostring(err or release_error)})
end
