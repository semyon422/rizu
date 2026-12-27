require("pkg_config")
require("love.timer")
require("love.filesystem")
local ffi = require("ffi")
local AudioPreviewPlayer = require("rizu.preview.AudioPreviewPlayer")

local bass = require("bass")
local MixerSource = require("rizu.engine.audio.bass.MixerSource")
local Master = require("rizu.engine.audio.bass.Master")
local Provider = require("rizu.engine.audio.bass.Provider")
local Output = require("rizu.engine.audio.sdl.Output")
local IProvider = require("rizu.engine.audio.IProvider")
local Engine = require("rizu.engine.audio.Engine")
local ChartAudio = require("rizu.engine.audio.ChartAudio")
local OutputConfig = require("rizu.engine.audio.OutputConfig")

---@alias rizu.engine.audio.PlaybackWorker.Command
---| {op: "stop"}
---| {op: "preview", id: integer, data: string, dir?: string, rate: number, volume: number, tempo: boolean, fft?: integer}
---| {op: "preview_play"|"preview_pause"|"preview_stop", id: integer}
---| {op: "preview_seek", id: integer, position: number, serial: integer}
---| {op: "preview_rate", id: integer, rate: number}
---| {op: "preview_volume", id: integer, volume: number}
---| {op: "preview_fft", id: integer, size: integer}
---| {op: "ui", name: string, data: string}
---| {op: "ui_volume", volume: number}
---| {op: "mute", muted: boolean}
---| {op: "volume", generation: integer, music: number, keysounds: number}
---| {op: "offset", generation: integer, offset: number}
---| {op: "load", generation: integer, sounds: rizu.ChartAudioSound[], sample_names: {[string]: integer}, resources: {[string]: string}, mode: {primary: string, secondary: string}}
---| {op: "play"|"pause"|"unload", generation: integer}
---| {op: "seek", generation: integer, position: number, serial?: integer}
---| {op: "rate", generation: integer, rate: number}
---| {op: "sample", generation: integer, name: string, volume: number?, data?: string, offset?: number?}

---@class rizu.engine.audio.PlaybackWorker.Snapshot
---@field generation integer
---@field playing boolean
---@field serial integer
---@field has_music boolean
---@field ui_voices integer
---@field preview {id: integer, start: number, finish: number, position: number, rate: number, serial: integer, fft: string?, error: string?}?
---@field position number
---@field timestamp number
---@field rate number
---@field status rizu.audio.OutputRuntimeStatus?
---@field error string?

---@type love.Channel, love.Channel, rizu.audio.OutputConfigData, integer?
local commands, snapshots, config, device = ...
local engine = Engine()
local playing = false
local native_bass = false
local generation = -1
local rate = 1
local serial = 0
---@type rizu.audio.bass.MixerSource
local ui
---@type rizu.engine.audio.bass.Master
local output

local preview = AudioPreviewPlayer(nil, true)
local preview_id, preview_serial = 0, 0
local preview_error ---@type string?
local attached = false
local last_fft, next_fft = nil, 0

local function updatePreview()
	if preview_id == 0 then return end
	preview:update()
	if preview.audio_source and attached ~= preview.is_playing then
		attached = preview.is_playing
		output:attach(preview.audio_source, attached, true)
	end
end

local function updateOutput()
	updatePreview()
	ui:update()
	output:update()
end

local function previewState()
	if preview_id == 0 then return end
	local start, finish = preview:getRange()
	-- Spectrum data is for display. Keep FFT work off the device refill cadence.
	local now = love.timer.getTime()
	if preview.is_playing and preview.fft_size and now >= next_fft then
		local fft = preview:getFFT()
		last_fft = fft and ffi.string(fft, preview.fft_size * 2) or nil
		next_fft = now + 1 / 60
	end
	local mixed = attached and native_bass
	return {
		id = preview_id, serial = preview_serial, start = start, finish = finish,
		position = preview:getPosition(mixed), rate = mixed and preview.rate or 0,
		fft = last_fft, error = preview_error,
	}
end

local function publish()
	local status = OutputConfig.getRuntimeStatus()
	-- Native BASS advances the decoder in blocks. Only the playing mixer tracks audible time.
	local position = engine:getPosition(playing and native_bass) or 0
	if status and playing then
		position = output:getPosition(position, rate)
	end
	snapshots:clear()
	snapshots:push({
		generation = generation,
		playing = playing,
		position = position,
		serial = serial,
		has_music = engine.mixer ~= nil and not engine.mixer.empty,
		ui_voices = #ui.active_sounds,
		preview = previewState(),
		timestamp = love.timer.getTime(),
		rate = rate,
		status = status,
	})
end

---@param command rizu.engine.audio.PlaybackWorker.Command
local function handle(command)
	if command.op == "preview" then
		preview_error = nil
		last_fft, next_fft = nil, 0
		preview_id, preview_serial = command.id, 0
		attached = false
		if command.dir then
			preview:load(command.data, command.dir, command.tempo)
		else
			local ok, err = pcall(preview.loadRemote, preview, command.data)
			if not ok or preview.max_time == 0 then
				preview:stop()
				preview_error = ok and "Cannot decode audio preview" or tostring(err)
				return
			end
		end
		preview:setVolume(command.volume or 1)
		preview:setRate(command.rate)
		if command.fft then preview:setFFTSize(command.fft) end
	elseif command.id then
		if command.id ~= preview_id then return end
		-- Reattach in updatePreview with fresh position history and frequency.
		local seek = command.op == "preview_seek" and native_bass
		local change_rate = command.op == "preview_rate" and preview.rate ~= command.rate
		if attached and (seek or change_rate) then
			output:attach(preview.audio_source, false)
			attached = false
		end
		if command.op == "preview_stop" then
			preview:stop()
			preview_id, attached = 0, false
		elseif command.op == "preview_play" then
			preview:resume()
		elseif command.op == "preview_pause" then
			preview:pause()
		elseif command.op == "preview_seek" then
			preview_serial = command.serial
			preview:seek(command.position)
		elseif command.op == "preview_volume" then
			preview:setVolume(command.volume or 1)
		elseif command.op == "preview_rate" then
			preview:setRate(command.rate)
		elseif command.op == "preview_fft" then
			preview:setFFTSize(command.size)
		end
	elseif command.op == "ui" then
		ui:playSample(command.data, 1, nil, command.name)
	elseif command.op == "ui_volume" then
		ui:setVolume(command.volume or 1)
	elseif command.op == "mute" then
		output:setMuted(command.muted)
	elseif command.op == "load" then
		if command.generation <= generation then return end
		engine:unload()
		playing = false
		generation = command.generation
		local chart_audio = ChartAudio()
		chart_audio.sounds = command.sounds
		chart_audio.keysounds = command.sample_names
		engine:setAudioMode(command.mode)
		engine:loadPrepared(chart_audio, command.resources, updateOutput)
		rate, serial = 1, 0
	elseif command.op == "stop" or command.generation ~= generation or not engine.chart_audio then
		return
	elseif command.op == "unload" then
		engine:unload()
		playing = false
	elseif command.op == "play" then
		if playing then return end
		engine:play()
		output:attach(engine.source, true)
		output:attach(engine.foregroundSource, true)
		playing = true
	elseif command.op == "pause" then
		if not playing then return end
		output:attach(engine.source, false)
		output:attach(engine.foregroundSource, false)
		engine:pause()
		playing = false
	elseif command.op == "seek" or command.op == "offset" then
		if command.op == "offset" and command.offset == engine.offset then return end
		-- Discard the mixer's old position history before rebasing the music stream.
		local reattach = playing and native_bass
		if reattach then output:attach(engine.source, false) end
		if command.op == "seek" then
			serial = command.serial or serial + 1
			engine:setPosition(command.position)
			if playing then output:clear() end
		else
			engine:setOffset(command.offset)
		end
		if reattach then output:attach(engine.source, true) end
	elseif command.op == "volume" then
		engine:setVolume(command.music, command.keysounds)
	elseif command.op == "rate" then
		rate = command.rate
		engine:setRate(rate)
	elseif command.op == "sample" then
		if command.data then engine.resources[command.name] = command.data end
		engine:playSample(command.name, command.volume, command.offset)
	end
end

local function run()
	local sdl = OutputConfig.isSdl(config.backend)
	if device then
		if bass.BASS_SetDevice(device) == 0 and not (device == 0 and bass.initNoSound()) then
			return "Could not select the BASS output device"
		end
	elseif not bass.initNoSound() then
		return "Could not initialize the audio worker's BASS device"
	end
	OutputConfig.set(config)
	-- All backends mix all live channels into one app-owned output.
	engine.provider = Provider(true)
	engine.provider.createOutput = IProvider.createOutput
	ui = MixerSource(false, "float32", true)
	if OutputConfig.isBassWasapi(config.backend) then
		output = require("rizu.engine.audio.wasapi.Output")({ui}, config)
	elseif sdl then
		output = Output({ui}, config)
	else
		output = Master({ui})
		native_bass = true
	end
	output:play()
	publish()
	while true do
		local status = OutputConfig.getRuntimeStatus()
		---@type rizu.engine.audio.PlaybackWorker.Command?
		local command
		if status or playing or preview_id ~= 0 or #ui.active_sounds > 0 then
			command = commands:demand(status and math.max(0.001, status.period_ms / 2000) or 0.005)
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
		updateOutput()
		publish()
	end
end

local ok, err = pcall(run)
local released, release_error = pcall(function()
	if output then output:release() end
	preview:release()
	engine:unload()
	if ui then ui:release() end
end)
if not ok or err or not released then
	snapshots:clear()
	snapshots:push({error = tostring(err or release_error)})
end
