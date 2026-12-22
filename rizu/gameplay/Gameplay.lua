local class = require("class")
local GameplaySession = require("rizu.gameplay.GameplaySession")
local Settings = require("rizu.config.Settings")

---@alias rizu.gameplay.Gameplay.Bounds {start_time: number, duration: number, mode?: string, rate?: number, inputmode?: string}

---@class rizu.gameplay.Gameplay.Chart
---@field chart chart.Chart
---@field chartmeta sea.Chartmeta
---@field chartdiff rizu.gameplay.Gameplay.Bounds?

---@class rizu.gameplay.Gameplay.Options
---@field base (rizu.gameplay.ReplayBase|sea.ReplayBase)?
---@field resources table?
---@field resource_paths table?
---@field audio_disabled boolean?
---@field bindings table?
---@field settings table?
---@field play_type ("manual"|"auto"|"replay")?
---@field frames rizu.ReplayFrame[]?

---One play, with a caller-provided clock and already resolved resources.
---@class rizu.gameplay.Gameplay
---@operator call: rizu.gameplay.Gameplay
---@field gamemode rizu.gameplay.Gamemode
---@field input rizu.gameplay.GamemodeInput
---@field rhythm_engine rizu.RhythmEngine?
---@field result rizu.gameplay.ScoreResult?
---@field playfield rizu.gameplay.Playfield?
---@field gameplay_session rizu.GameplaySession?
---@field data rizu.gameplay.Gameplay.Chart?
---@field options rizu.gameplay.Gameplay.Options?
---@field complete boolean?
---@field fail_stopped boolean?
local Gameplay = class()

Gameplay.threaded_input = false

---@return boolean
function Gameplay:usesEventTime()
	return self.gamemode.deferred_input or self.threaded_input
end

---@param settings rizu.config.Config
---@param clock time.ITimer
---@param playfield rizu.gameplay.Playfield?
function Gameplay:new(settings, clock, playfield)
	self.settings = settings
	self.clock = clock
	self.playfield = playfield
end

---@param rhythm_engine rizu.RhythmEngine
---@param gamemode rizu.gameplay.Gamemode
---@param data rizu.gameplay.Gameplay.Chart
---@param base rizu.gameplay.ReplayBase|sea.ReplayBase
---@param settings rizu.config.Config
---@param options rizu.gameplay.Gameplay.Options
---@param checkpoint (fun())?
function Gameplay.loadEngine(rhythm_engine, gamemode, data, base, settings, options, checkpoint)
	local keys = Settings.keys

	local chart = assert(data.chart)
	local chartmeta = assert(data.chartmeta)
	local chartdiff = assert(data.chartdiff)

	rhythm_engine:setChart(chart, chartmeta, chartdiff)
	rhythm_engine.mode = gamemode.name
	rhythm_engine:setAutoKeySound(settings:getBoolean(keys.gameplay.auto_key_sound))
	rhythm_engine:setAudioEnabled(not options.audio_disabled)
	rhythm_engine:load(checkpoint)
	if checkpoint then checkpoint() end
	rhythm_engine:setAudioMode({
		primary = settings:getChoice(keys.audio.mode_primary),
		secondary = settings:getChoice(keys.audio.mode_secondary),
	})
	rhythm_engine:loadAudio(options.resources or {}, checkpoint)
	if checkpoint then checkpoint() end
	if settings:getBoolean(keys.gameplay.bga) then
		rhythm_engine:loadVisuals(options.resources or {}, options.resource_paths)
		if checkpoint then checkpoint() end
	end

	rhythm_engine:setRate(base.rate)
	gamemode:configureEngine(rhythm_engine, base, settings, options.settings or gamemode.settings)
	if checkpoint then checkpoint() end

	rhythm_engine:setPlayTime(chartdiff.start_time, chartdiff.duration + rhythm_engine:getPlayPadding())
	rhythm_engine:setTimeToPrepare(settings:getNumber(keys.gameplay.time_prepare))
	rhythm_engine:setAdjustFactor(settings:getNumber(keys.audio.adjust_rate))

	rhythm_engine:setVisualRate(
		settings:getNumber(keys.gameplay.speed),
		settings:getBoolean(keys.gameplay.scale_speed)
	)
end

---@param mode rizu.gameplay.Gamemode
---@param base (rizu.gameplay.ReplayBase|sea.ReplayBase)?
---@return rizu.RhythmEngine
function Gameplay:replaceEngine(mode, base)
	self:unloadVolume()
	if self.rhythm_engine then self.rhythm_engine:unload() end
	local engine = mode:createEngine(base)
	self.rhythm_engine = engine
	self.result = nil
	return engine
end

---@param mode rizu.gameplay.Gamemode
---@param data rizu.gameplay.Gameplay.Chart
---@param options rizu.gameplay.Gameplay.Options?
---@param checkpoint (fun())?
function Gameplay:load(mode, data, options, checkpoint)
	options = options or {}
	local base = options.base or mode.ReplayBase()
	if not options.base and mode.configurePlay then
		mode:configurePlay(self.settings, base, data.chartmeta)
	end
	if not data.chartdiff then
		local config = Gameplay.getConfig(self.settings)
		local bounds = mode:prepare(data.chart, base, data.chartmeta, config)
		data = {chart = data.chart, chartmeta = data.chartmeta, chartdiff = bounds}
	end
	self.loaded = false
	self.gamemode, self.data, self.options = mode, data, options
	local engine = self:replaceEngine(mode, base)
	Gameplay.loadEngine(engine, mode, data, base, self.settings, options, checkpoint)
	self:loadVolume()

	self.input_debounce = self.settings:getNumber(Settings.keys.gameplay.input_debounce_ms) / 1000
	---@type table<string, number>
	self.next_press = {}
	---@type table<string, boolean>
	self.keys_down = {}
	self.input = mode:createInput(options.bindings or mode.bindings, tostring(data.chart.inputMode))
	local session = GameplaySession(engine)
	self.gameplay_session = session
	local play_type = options.play_type or "manual"
	session:setPlayType(play_type)
	local input_offset = 0
	if play_type == "manual" and self.settings:getBoolean(Settings.keys.misc.enable_cheats) then
		input_offset = self.settings:getNumber(Settings.keys.gameplay.offset_input)
	end
	engine:setInputOffset(input_offset)
	if play_type == "replay" and options.frames then session:setReplayFrames(options.frames) end
	engine:setGlobalTime(self.clock:getTime())
	self.complete = false
	self.fail_stopped = false
	if self.playfield then self.playfield:load(engine) end
end

function Gameplay:retry()
	if self.playfield then self.playfield:unload() end
	self:load(self.gamemode, self.data, self.options)
	self:play()
end

function Gameplay:finish()
	if self.complete then return end
	self.complete = true
	self.result = self.rhythm_engine:getResult()
	self:pause()
end

function Gameplay:unload()
	self.loaded = false
	if self.playfield then
		self.playfield:unload()
		self.playfield:clearSkin()
	end
	self:unloadVolume()
	self:clearAttempt()
end

function Gameplay:clearAttempt()
	if self.rhythm_engine then self.rhythm_engine:unload() end
	self.rhythm_engine = nil
	self.gameplay_session = nil
	self.data = nil
	self.options = nil
end

function Gameplay:advance()
	self.gameplay_session:update(self.clock:getTime())
end

---@return rizu.gameplay.Playfield?
function Gameplay:getPlayfield()
	if self.loaded then return self.playfield end
end

---@param dt number
---@param after_inputs boolean? Omit for a single update after input. Rizu splits the frame into two passes.
function Gameplay:update(dt, after_inputs)
	if not self.loaded then return end
	if after_inputs ~= false or not self:usesEventTime() then
		self:advance()
	end
	local field = not after_inputs and self:getPlayfield()
	if field then
		field:update(dt)
		field:updateBackgroundHud(dt)
		field:updateHud(dt)
	end
end

---@param width number
---@param height number
---@param transform love.Transform
function Gameplay:draw(width, height, transform)
	local field = self:getPlayfield()
	if not field then return end
	field:drawBackgroundHud(width, height, transform)
	field:draw(width, height, transform)
	field:drawHud(width, height, transform)
end

function Gameplay:updateVolume()
	local settings = self.settings
	local keys = Settings.keys.audio
	---@type string?
	local format_key = keys.volume_keysounds_format[self.rhythm_engine.chartmeta.format]
	local format_volume = format_key and settings:getNumber(format_key) or 1
	self.rhythm_engine:setVolume({
		master = settings:getNumber(keys.volume_master),
		music = settings:getNumber(keys.volume_music),
		keysounds = settings:getNumber(keys.volume_keysounds) * format_volume,
	})
end

function Gameplay:loadVolume()
	local settings = self.settings
	local keys = Settings.keys.audio
	---@type string?
	local format_key = keys.volume_keysounds_format[self.rhythm_engine.chartmeta.format]
	local update_volume = function()
		self:updateVolume()
	end
	self.unsubscribe_volume = {
		settings:subscribeNumber(keys.volume_master, update_volume),
		settings:subscribeNumber(keys.volume_music, update_volume),
		settings:subscribeNumber(keys.volume_keysounds, update_volume),
	}
	if format_key then
		table.insert(self.unsubscribe_volume, settings:subscribeNumber(format_key, update_volume))
	end
	self:updateVolume()
end

function Gameplay:unloadVolume()
	if not self.unsubscribe_volume then
		return
	end
	for _, unsubscribe in ipairs(self.unsubscribe_volume) do
		unsubscribe()
	end
	self.unsubscribe_volume = nil
end

function Gameplay:play()
	self.loaded = true
	self.gameplay_session:play(true)
end

function Gameplay:pause()
	self.gameplay_session:pause()
end

function Gameplay:skipIntro()
	self.gameplay_session:skipIntro()
end

function Gameplay:skip()
	if self.rhythm_engine then
		self.rhythm_engine:setTime(math.huge)
	end
end

---@param event {name: string, time?: number, [integer]: any}
function Gameplay:receive(event)
	if self.complete or self.fail_stopped then return end
	local virtual_event = self.input:transform(event)
	if not virtual_event then return end

	local time = self:usesEventTime() and event.time or self.clock:getTime()
	if self.input_debounce and self.input_debounce > 0 then
		-- Virtual IDs are reused as soon as a key is released.
		---@type string?
		local key
		if event.name == "inputchanged" and event[1] == "keyboard" then
			key = event[3]
		elseif event.name == "keypressed" or event.name == "keyreleased" then
			key = event[2] or event[1]
		end
		if key and virtual_event.value then
			local now = event.time or time
			if self.keys_down[key] or now < (self.next_press[key] or -math.huge) then return end
			self.next_press[key] = now + self.input_debounce
			self.keys_down[key] = true
		elseif key then
			if not self.keys_down[key] then return end
			self.keys_down[key] = nil
		end
	end
	self.gameplay_session:receive(virtual_event, time, self.threaded_input)
end

---@param x number
---@param y number
---@param time number
function Gameplay:movePointer(x, y, time)
	if self.loaded and not self.complete and self.input.move then
		self.gameplay_session:receive(self.input:move(x, y), time)
	end
end

---@param settings rizu.config.Config
---@return rizu.GameplayChartConfig
function Gameplay.getConfig(settings)
	local keys = Settings.keys.gameplay
	return {
		tempoFactor = settings:getChoice(keys.tempo_factor),
		primaryTempo = settings:getNumber(keys.primary_tempo),
		autoKeySound = settings:getBoolean(keys.auto_key_sound),
		swapVelocityType = settings:getBoolean(keys.swap_velocity_type),
	}
end

return Gameplay
