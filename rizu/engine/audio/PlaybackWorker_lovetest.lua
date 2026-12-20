local ffi = require("ffi")
local Wave = require("audio.Wave")
require("rizu.engine.audio.sdl.Native")

local test = {}

---@param t testing.T
function test.playback_without_game_updates(t)
	local C = ffi.C
	ffi.cdef [[
		void SDL_QuitSubSystem(SDL_InitFlags flags);
		bool SDL_ResetHint(const char *name);
	]]
	local audio = 0x10
	local init = C.SDL_WasInit(audio) == 0
	if init then
		C.SDL_SetHint("SDL_AUDIO_DRIVER", "dummy")
		assert(C.SDL_InitSubSystem(audio))
	end
	local commands = love.thread.newChannel()
	local snapshots = love.thread.newChannel()
	local worker = love.thread.newThread("rizu/engine/audio/PlaybackWorker.lua")
	worker:start(commands, snapshots, {backend = "sdl3_pipewire", period = 5, buffer = 20})

	---@param predicate fun(state: rizu.engine.audio.PlaybackWorker.Snapshot): boolean
	---@return rizu.engine.audio.PlaybackWorker.Snapshot
	local function waitFor(predicate)
		local deadline = love.timer.getTime() + 3
		repeat
			---@type rizu.engine.audio.PlaybackWorker.Snapshot?
			local state = snapshots:demand(0.1)
			if state then
				assert(not state.error, state.error)
				if predicate(state) then return state end
			end
			assert(not worker:getError(), worker:getError())
		until love.timer.getTime() > deadline
		error("Timed out waiting for audio worker")
	end

	local ok, err = pcall(function()
		local wave = Wave()
		wave:initBuffer(2, 44100 * 2)
		commands:push({
			op = "load", generation = 1,
			sounds = {{name = "music", time = 0}},
			resources = {music = wave:encode()},
			mode = {primary = "bass_sample", secondary = "bass_sample"},
		})
		commands:push({op = "play", generation = 1})
		waitFor(function(s) return s.playing end)
		commands:push({op = "sample", generation = 1, name = "music", volume = 0.5})
		love.timer.sleep(0.15)
		local state = waitFor(function(s) return s.position > 0.05 end)
		t:assert(assert(state.status).queued_ms > 0)
		commands:push({op = "pause", generation = 1})
		waitFor(function(s) return not s.playing end)
		commands:push({op = "play", generation = 0})
		commands:push({op = "seek", generation = 1, position = 1})
		local after_seek = waitFor(function(s) return s.position > 0.9 end)
		t:eq(after_seek.playing, false)
		commands:push({op = "unload", generation = 1})
		waitFor(function(s) return s.position == 0 end)
	end)
	commands:push({op = "stop"})
	worker:wait()
	if init then
		C.SDL_QuitSubSystem(audio)
		C.SDL_ResetHint("SDL_AUDIO_DRIVER")
	end
	assert(ok, err)
	t:eq(worker:getError(), nil)
end

return test
