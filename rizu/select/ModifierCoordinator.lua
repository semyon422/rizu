local class = require("class")
local ModifierModel = require("sphere.models.ModifierModel")
local ModifiersMetaState = require("sea.compute.ModifiersMetaState")
local InputMode = require("chart.core.InputMode")
local ColumnsOrder = require("sea.chart.ColumnsOrder")
local chart_types = require("sea.chart.types")
local Settings = require("rizu.config.Settings")
local ScoringSettings = require("rizu.gamemodes.mania.ScoringSettings")

---@class rizu.select.ModifierCoordinator
---@operator call: rizu.select.ModifierCoordinator
local ModifierCoordinator = class()

---@param chartSelector rizu.select.ChartSelector
---@param scoreSelector rizu.select.ScoreSelector
---@param modifierSelectModel sphere.ModifierSelectModel
---@param modifierConfigPersistence rizu.select.IModifierConfigPersistence
---@param multiplayerModel rizu.MultiplayerModel
---@param timeRateModel sphere.TimeRateModel
---@param previewModel rizu.preview.PreviewModel
function ModifierCoordinator:new(
	chartSelector,
	scoreSelector,
	modifierSelectModel,
	modifierConfigPersistence,
	multiplayerModel,
	timeRateModel,
	previewModel
)
	self.chartSelector = chartSelector
	self.scoreSelector = scoreSelector
	self.modifierSelectModel = modifierSelectModel
	self.modifierConfigPersistence = modifierConfigPersistence
	self.multiplayerModel = multiplayerModel
	self.timeRateModel = timeRateModel
	self.configurator = timeRateModel.configurator
	self.previewModel = previewModel
	
	self.state = ModifiersMetaState()
end

function ModifierCoordinator:load()
	self.modifierConfigPersistence:loadReplayBase(self.configurator)
	self.modifierSelectModel:updateAdded()
	
	self:applySelectionModifierMeta()
end

function ModifierCoordinator:unload()
	self.modifierConfigPersistence:saveReplayBase(self.configurator)
end

function ModifierCoordinator:applySelectionModifierMeta()
	local chartview = self.chartSelector.chartview
	-- A chartview still loading is not playable either; keep the player's column order for it.
	if not self.chartSelector:isPlayableChartview(chartview) then
		return
	end

	local replayBase = self.scoreSelector:buildSelectionReplayBase(chartview)
	self:applyModifierMetaToReplayBase(replayBase, chartview)
	self.configurator:importReplayBase(replayBase)
end

function ModifierCoordinator:applyManualModifierMeta()
	self:applyModifierMetaToCurrentReplayBase()
end

---@param fromSelection boolean?
function ModifierCoordinator:applyModifierMeta(fromSelection)
	if fromSelection then
		self:applySelectionModifierMeta()
	else
		self:applyManualModifierMeta()
	end
end

function ModifierCoordinator:applyModifierMetaToCurrentReplayBase()
	local chartview = self.chartSelector.chartview
	if not self.chartSelector:isPlayableChartview(chartview) then
		return
	end

	self:applyModifierMetaToReplayBase(self.configurator, chartview)
end

---@param inputmode string
---@param modifiers sea.Modifier[]
---@return sea.ModifiersMetaState
function ModifierCoordinator.getModifierMeta(inputmode, modifiers)
	local state = ModifiersMetaState(InputMode(inputmode))
	ModifierModel:applyMeta(modifiers, state)
	return state
end

---@param replayBase sea.ReplayBase|rizu.gameplay.ReplayBaseConfigurator
---@param chartview rizu.library.LocatedChartview
function ModifierCoordinator:applyModifierMetaToReplayBase(replayBase, chartview)
	self.previewModel:setRate(replayBase.rate)
	self.state = ModifierCoordinator.getModifierMeta(chartview.inputmode, replayBase.modifiers)

	if replayBase.columns_order and #replayBase.columns_order ~= self.state.inputMode:getColumns() then
		replayBase.columns_order = nil
	end
end

---@param settings rizu.config.Config
local function clearColumnToggles(settings)
	for _, name in ipairs({"random_columns", "random_sides", "mirror_all", "mirror_left", "mirror_right"}) do
		settings:setBoolean(Settings.keys.replay_base[name], false)
	end
end

---@param order integer[]?
---@return boolean copied
function ModifierCoordinator:copyColumnOrder(order)
	local inputMode = self.state.inputMode
	if not chart_types.columns_order(order) or order and #order ~= inputMode:getColumns() then
		return false
	end
	clearColumnToggles(self.configurator.settings)
	self.configurator.columns_order = ColumnsOrder(inputMode, order):export()
	self.modifierSelectModel:change()
	return true
end

---@param base sea.ChartplayBase
---@return boolean copied
---@return string? err
function ModifierCoordinator:copyReplayBase(base)
	local valid, err = ScoringSettings.canCopyFromScore(base)
	if not valid then return false, err end
	for _, mod in ipairs(base.modifiers) do
		if type(mod.id) ~= "number" or not ModifierModel:getModifier(mod.id) then
			return false, "Unsupported score modifier"
		end
	end
	local order = base.columns_order
	if not chart_types.columns_order(order) then return false, "Invalid column order" end
	local chart = self.chartSelector.chartview
	if chart and chart.inputmode then
		local ok, state = pcall(ModifierCoordinator.getModifierMeta, chart.inputmode, base.modifiers)
		if not ok then return false, "Invalid score modifiers" end
		if order and #order ~= state.inputMode:getColumns() then
			return false, "Column order does not match the modified chart"
		end
		self.state = state
	elseif order then
		return false, "No chart selected"
	end
	local settings = self.configurator.settings
	self.configurator:importReplayBase(base)
	self.modifierSelectModel:updateAdded()
	self.modifierSelectModel.modifierIndex = #base.modifiers + 1
	clearColumnToggles(settings)
	ScoringSettings.copyFromScore(settings, base)
	self.timeRateModel:notifyChanged()
	return true
end

function ModifierCoordinator:syncManualReplayBaseToMultiplayer()
	self.multiplayerModel.client:updateReplayBase()
end

function ModifierCoordinator:update()
	if self.modifierSelectModel:isChanged() then
		self:syncManualReplayBaseToMultiplayer()
		self:applyManualModifierMeta()
	end
end

return ModifierCoordinator
