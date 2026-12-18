local class = require("class")
local Settings = require("rizu.config.Settings")
local Gamemodes = require("rizu.gameplay.Gamemodes")

---@class rizu.RhythmEngineLoader
---@operator call: rizu.RhythmEngineLoader
local RhythmEngineLoader = class()

---@param replayBase rizu.gameplay.ReplayBase|sea.ReplayBase Of the chart's gamemode.
---@param computeContext sea.ComputeContext
---@param settings rizu.config.Config
---@param resources {[string]: string}
---@param resource_paths {[string|integer]: string}?
function RhythmEngineLoader:new(replayBase, computeContext, settings, resources, resource_paths)
	self.replayBase = replayBase
	self.computeContext = computeContext
	self.settings = settings
	self.resources = resources
	self.resource_paths = resource_paths
end

---@param enabled boolean
function RhythmEngineLoader:setAudioEnabled(enabled)
	self.audioEnabled = enabled
end

---@param rhythm_engine rizu.RhythmEngine
---@param checkpoint (fun())?
---@param gamemode rizu.gameplay.Gamemode?
function RhythmEngineLoader:load(rhythm_engine, checkpoint, gamemode)
	local computeContext = self.computeContext
	local replayBase = self.replayBase
	local settings = self.settings
	local keys = Settings.keys

	local chart = assert(computeContext.chart)
	local chartmeta = assert(computeContext.chartmeta)
	local chartdiff = assert(computeContext.chartdiff)

	gamemode = gamemode or Gamemodes[chartmeta.mode]
	rhythm_engine:setChart(chart, chartmeta, chartdiff)
	rhythm_engine.mode = gamemode.name
	rhythm_engine:setAutoKeySound(settings:getBoolean(keys.gameplay.auto_key_sound))
	rhythm_engine:setAudioEnabled(self.audioEnabled)
	rhythm_engine:load(checkpoint)
	if checkpoint then checkpoint() end
	rhythm_engine:setAudioMode({
		primary = settings:getChoice(keys.audio.mode_primary),
		secondary = settings:getChoice(keys.audio.mode_secondary),
	})
	rhythm_engine:loadAudio(self.resources, checkpoint)
	if checkpoint then checkpoint() end
	if settings:getBoolean(keys.gameplay.bga) then
		rhythm_engine:loadVisuals(self.resources, self.resource_paths)
		if checkpoint then checkpoint() end
	end

	rhythm_engine:setRate(replayBase.rate)
	gamemode:configureEngine(rhythm_engine, replayBase, settings)
	if checkpoint then checkpoint() end

	rhythm_engine:setPlayTime(chartdiff.start_time, chartdiff.duration + rhythm_engine:getPlayPadding())
	rhythm_engine:setTimeToPrepare(settings:getNumber(keys.gameplay.time_prepare))
	rhythm_engine:setAdjustFactor(settings:getNumber(keys.audio.adjust_rate))

	rhythm_engine:setVisualRate(
		settings:getNumber(keys.gameplay.speed),
		settings:getBoolean(keys.gameplay.scale_speed)
	)
end

return RhythmEngineLoader
