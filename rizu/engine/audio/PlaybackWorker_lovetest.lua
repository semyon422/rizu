local C = require("sdl3.audio")
local Playback = require("rizu.engine.audio.Playback")
local OutputConfig = require("rizu.engine.audio.OutputConfig")
local AudioPreview = require("rizu.preview.AudioPreview")
local ThreadedPlayer = require("rizu.preview.ThreadedPlayer")
local RhythmEngine = require("rizu.engine.RhythmEngine")
local Sounds = require("ui.Sounds")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")
local ChartFactory = require("chart.format.notechart.ChartFactory")
local Wave = require("audio.Wave")

local test = {}

---@param t testing.T
function test.playback_without_game_updates(t)
	local audio = C.SDL_INIT_AUDIO
	local init = C.SDL_WasInit(audio) == 0
	if init then
		C.SDL_SetHint("SDL_AUDIO_DRIVER", "dummy")
	end
	local previous = OutputConfig.get()
	local model = require("rizu.app.AudioModel")()
	model:load({period = 5, buffer = 20}, nil, "sdl3_default")
	t:assert(model.worker_only, model.startup_warning)
	if init then
		t:eq(model:getStatus().device_driver, "dummy")
		t:eq(C.init(128, "wasapi"), nil)
	end
	Playback.start(0)

	---@param predicate fun(state: rizu.engine.audio.PlaybackWorker.Snapshot): boolean
	---@return rizu.engine.audio.PlaybackWorker.Snapshot
	local function waitFor(predicate)
		local deadline = love.timer.getTime() + 3
		repeat
			Playback.poll()
			assert(not Playback.error, Playback.error)
			local state = Playback.state
			if state and predicate(state) then return state end
			love.timer.sleep(0.001)
		until love.timer.getTime() > deadline
		error("Timed out waiting for audio worker")
	end

	local path = "test-worker-" .. tostring(love.timer.getTime()) .. ".audio_preview"
	local ok, err = pcall(function()
		waitFor(function() return true end)
		t:eq(model:getStatus().transport, "SDL3")
		local wave = Wave()
		wave:initBuffer(2, 44100 * 2)
		local data = wave:encode()
		local settings = Settings.createConfig(FakeFilesystem())
		local player = ThreadedPlayer(settings)
		player:setFFTSize(4096)
		assert(player:load("broken audio"))
		waitFor(function(s) return s.preview ~= nil and s.preview.error ~= nil end)
		t:assert(player:update() ~= nil)
		assert(player:load(data))
		player:resume()
		waitFor(function(s) return s.preview ~= nil and s.preview.position > 0.05 end)
		for i = 1, 100 do
			player:setRate(0.25 + (i % 40) * 0.05)
			love.timer.sleep(0.005)
		end
		waitFor(function(s) return s.preview ~= nil and s.preview.position > 0.4 end)
		t:assert(player:getFFT() ~= nil)
		player:pause()
		player:seek(0.5)
		waitFor(function(s) return s.preview ~= nil and s.preview.serial == 1 end)
		t:aeq(player:getPosition(), 0.5, 0.001)
		local app = require("rizu.app.App")({settings = settings} --[[@as sphere.Persistence]])
		app.audioModel = model
		local state = "ready"
		local game = {
			app = app,
			editorModel = {isLoaded = function() return false end},
			gameplayInteractor = {getState = function() return state end},
			previewModel = {getAudioPlayer = function() return player end},
		}
		local api = require("rizu.api.App")(game --[[@as rizu.game.GameController]])
		t:eq(api:getAudioDevices(), nil)
		t:eq(api:setAudioDevice(""), false)
		state = "loading"
		t:eq(api:setAudioDevice(""), false)
		state = "empty"
		local devices = assert(api:getAudioDevices())
		local key = devices[1].key
		assert(api:setAudioDevice(key))
		t:eq(settings:getStringMap(Settings.keys.audio.devices).sdl3_default, key)
		waitFor(function(s) return s.preview ~= nil and s.preview.serial == 1 end)
		t:aeq(player:getPosition(), 0.5, 0.001)
		player:resume()
		waitFor(function(s) return s.preview ~= nil and s.preview.position > 0.55 end)
		model.lookupDevice = function() return 2147483647 end
		t:eq(api:setAudioDevice("invalid"), false)
		model.lookupDevice = nil
		t:eq(model.selected, key)
		waitFor(function(s) return s.preview ~= nil and s.preview.position > 0.6 end)
		assert(api:setAudioDevice(""))
		t:eq(settings:getStringMap(Settings.keys.audio.devices).sdl3_default, nil)
		waitFor(function(s) return s.preview ~= nil and s.preview.position > 0.65 end)
		player:stop()
		local preview = AudioPreview()
		preview.samples = {"slidertick.wav"}
		preview.events = {{time = 0, sample_index = 1, duration = 1, volume = 1}}
		assert(love.filesystem.write(path, preview:encode()))
		assert(player:load(path, "resources/aim/hitsounds"))
		player:seek(0)
		player:resume()
		waitFor(function(s) return s.preview ~= nil and s.preview.finish == 1 and s.preview.position > 0.05 end)
		player:stop()
		local rhythm = RhythmEngine()
		rhythm.chart = assert(ChartFactory():getCharts("chart.sph", [[
# metadata
title Test
input 4key

# sounds
01 music.wav

# notes
1000 =0 :01
0100 =1 :01
]]))[1].chart
		rhythm:setAudioEnabled(true)
		rhythm:loadAudio(setmetatable({}, {__index = function() return data end}))
		local engine = rhythm.audio_engine
		engine:setVolume(0.5, 0.3)
		engine:setOffset(0.01)
		engine:setPosition(0)
		engine:play()
		waitFor(function(s) return s.playing end)
		engine:playSample("hit.wav", 0.5)
		love.timer.sleep(0.15)
		local state = waitFor(function(s) return s.position > 0.05 end)
		t:assert(assert(state.status).queued_ms > 0)
		t:assert(assert(engine:getPosition()) > 0.05)
		engine:pause()
		waitFor(function(s) return not s.playing end)
		Sounds.load(Settings.createConfig(FakeFilesystem()))
		Sounds.play("click")
		waitFor(function(s) return s.ui_voices > 0 and not s.playing end)
		Playback.send({op = "play", generation = Playback.generation - 1})
		engine:setPosition(1)
		t:eq(engine:getPosition(), nil)
		local after_seek = waitFor(function(s) return s.position > 0.9 end)
		t:eq(after_seek.playing, false)
		engine:setRate(1.25)
		engine:play()
		waitFor(function(s) return s.playing and s.rate == 1.25 and s.position > 1 end)
		rhythm:unloadAudio()
		waitFor(function(s) return not s.has_music and not s.playing end)
		rhythm:setAutoKeySound(false)
		rhythm:loadAudio({["music.wav"] = data})
		engine:setPosition(-1)
		engine:play()
		waitFor(function(s) return s.playing and not s.has_music end)
		t:eq(engine:getPosition(), nil)
		rhythm:unloadAudio()
	end)
	Sounds.settings = nil
	Playback.stop()
	love.filesystem.remove(path)
	OutputConfig.set(previous)
	if init then
		C.SDL_QuitSubSystem(audio)
		C.SDL_ResetHint("SDL_AUDIO_DRIVER")
	end
	assert(ok, err)
	t:eq(Playback.thread, nil)
end

---@param t testing.T
function test.bass_worker_uses_initialized_device(t)
	local bass = require("bass")
	t:assert(bass.initNoSound())
	local previous = OutputConfig.get()
	OutputConfig.set({backend = "bass_default", period = 5, buffer = 20})
	Playback.start(bass.BASS_GetDevice())
	local player = ThreadedPlayer(Settings.createConfig(FakeFilesystem()))
	local wave = Wave()
	wave:initBuffer(2, 44100)
	player:setRate(1.5)
	assert(player:load(wave:encode()))
	player:resume()
	local deadline = love.timer.getTime() + 3
	repeat
		Playback.poll()
		love.timer.sleep(0.001)
	until (Playback.state and Playback.state.preview and Playback.state.preview.position > 0.05)
		or Playback.error or love.timer.getTime() > deadline
	local state = Playback.state
	local before = love.timer.getTime()
	local position = player:getPosition()
	local after = love.timer.getTime()
	player:seek(0.25)
	t:eq(player:getPosition(), 0.25)
	Playback.stop()
	OutputConfig.set(previous)
	assert(state, Playback.error)
	local preview = assert(state.preview)
	t:assert(preview.position > 0.05)
	t:le(preview.position + (before - state.timestamp) * 1.5, position)
	t:le(position, preview.position + (after - state.timestamp) * 1.5)
end

---@param t testing.T
function test.invalid_device_stops_worker(t)
	local previous = OutputConfig.get()
	OutputConfig.set({backend = "bass_default", period = 5, buffer = 20})
	Playback.start(2147483647)
	local deadline = love.timer.getTime() + 3
	repeat
		Playback.poll()
		love.timer.sleep(0.001)
	until Playback.error or love.timer.getTime() > deadline
	local stopped = Playback.thread == nil and Playback.error ~= nil
	Playback.stop()
	Playback.error = nil
	OutputConfig.set(previous)
	t:assert(stopped)
end

return test
