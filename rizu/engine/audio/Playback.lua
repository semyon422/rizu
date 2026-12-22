local OutputConfig = require("rizu.engine.audio.OutputConfig")

---@class rizu.engine.audio.Playback
---@field thread love.Thread?
---@field commands love.Channel
---@field snapshots love.Channel
---@field state rizu.engine.audio.PlaybackWorker.Snapshot?
---@field error string?
local Playback = {generation = 0}

function Playback.stop()
	if Playback.thread then
		Playback.commands:push({op = "stop"})
		Playback.thread:wait()
		Playback.thread = nil
		Playback.commands:clear()
		Playback.snapshots:clear()
	end
	Playback.state = nil
	OutputConfig.setRuntimeStatus(nil)
end

---@param message string
local function failed(message)
	Playback.error = message
	local config = OutputConfig.get()
	OutputConfig.set({backend = "bass_default", period = config.period, buffer = config.buffer})
	Playback.stop()
end

function Playback.poll()
	local worker = Playback.thread
	if not worker then return end
	---@type rizu.engine.audio.PlaybackWorker.Snapshot?
	local state = Playback.snapshots:pop()
	if state then
		Playback.state = state
		OutputConfig.setRuntimeStatus(state.status)
	end
	if (state and state.error) or not worker:isRunning() then
		failed(state and state.error or worker:getError() or "Audio worker stopped")
	end
end

---@param device integer
function Playback.start(device)
	Playback.stop()
	Playback.error = nil
	Playback.commands = love.thread.newChannel()
	Playback.snapshots = love.thread.newChannel()
	local ok, err = pcall(function()
		local worker = love.thread.newThread("rizu/engine/audio/PlaybackWorker.lua")
		worker:start(Playback.commands, Playback.snapshots, OutputConfig.get(), device)
		Playback.thread = worker
	end)
	if not ok then failed(tostring(err)) end
end

---@param command rizu.engine.audio.PlaybackWorker.Command
function Playback.send(command)
	if Playback.thread then Playback.commands:push(command) end
end

return Playback
