local ReplayBase = require("sea.replays.ReplayBase")
local ReplayBaseConfigurator = require("rizu.gameplay.ReplayBaseConfigurator")
local Settings = require("rizu.config.Settings")
local FakeFilesystem = require("fs.FakeFilesystem")
local TimeRateModel = require("sphere.models.TimeRateModel")
local ModifierCoordinator = require("rizu.select.ModifierCoordinator")

local test = {}

---@param chartview table?
---@param calls string[]
---@param is_changed boolean?
---@param candidateReplayBase sea.ReplayBase?
---@return rizu.select.ModifierCoordinator
local function createCoordinator(chartview, calls, is_changed, candidateReplayBase)
	local chartSelector = {
		chartview = chartview,
		isPlayableChartview = function(_, item)
			return item and item.inputmode ~= nil
		end,
	}
	local scoreSelector = {
		buildSelectionReplayBase = function()
			table.insert(calls, "selection-replay-base")
			local replayBase = candidateReplayBase or ReplayBase()
			replayBase.rate = 1.25
			return replayBase, true
		end,
	}
	local modifierSelectModel = {
		isChanged = function()
			return is_changed == true
		end,
		updateAdded = function()
			table.insert(calls, "modifiers-added")
		end,
	}
	local modifierConfigPersistence = {
		loadReplayBase = function(_, replayBase)
			table.insert(calls, "load-replay-base")
			replayBase.rate = 0.5
		end,
		saveReplayBase = function(_, replayBase)
			table.insert(calls, "save-replay-base:" .. tostring(replayBase.rate))
		end,
	}
	local multiplayerModel = {
		client = {
			updateReplayBase = function()
				table.insert(calls, "multiplayer")
			end,
		},
	}
	local configurator = ReplayBaseConfigurator(Settings.createConfig(FakeFilesystem()))
	configurator.columns_order = {1, 2, 3, 4}
	local previewModel = {
		setRate = function(_, rate)
			table.insert(calls, "preview-rate:" .. tostring(rate))
		end,
	}

	return ModifierCoordinator(
		chartSelector,
		scoreSelector,
		modifierSelectModel,
		modifierConfigPersistence,
		multiplayerModel,
		TimeRateModel(configurator),
		previewModel
	)
end

---@param t testing.T
function test.provisional_chartview_keeps_the_column_order(t)
	local calls = {}
	local coordinator = createCoordinator({chartfile_id = 1}, calls)
	coordinator.configurator.columns_order = {2, 1, 3, 4}

	t:has_not_error(function()
		coordinator:applyModifierMeta(true)
		coordinator:applyModifierMeta(false)
	end)

	t:tdeq(calls, {})
	t:tdeq(coordinator.configurator.columns_order, {2, 1, 3, 4})
end

---@param t testing.T
function test.playable_chartview_applies_modifier_meta(t)
	local calls = {}
	local coordinator = createCoordinator({inputmode = "4key"}, calls)

	coordinator:applySelectionModifierMeta()

	t:tdeq(calls, {
		"selection-replay-base",
		"preview-rate:1.25",
	})
	t:eq(coordinator.configurator.rate, 1.25)
end

---@param t testing.T
function test.selection_modifier_meta_does_not_sync_multiplayer(t)
	local calls = {}
	local coordinator = createCoordinator({inputmode = "4key"}, calls)

	coordinator:applySelectionModifierMeta()

	t:tdeq(calls, {
		"selection-replay-base",
		"preview-rate:1.25",
	})
end

---@param t testing.T
function test.manual_modifier_change_syncs_multiplayer_without_selection_import(t)
	local calls = {}
	local coordinator = createCoordinator({inputmode = "4key"}, calls, true)

	coordinator:update()

	t:tdeq(calls, {
		"multiplayer",
		"preview-rate:1",
	})
end

---@param t testing.T
function test.selection_candidate_is_validated_before_global_import(t)
	local calls = {}
	local candidateReplayBase = ReplayBase()
	candidateReplayBase.columns_order = {1, 2, 3}
	local coordinator = createCoordinator({inputmode = "4key"}, calls, nil, candidateReplayBase)

	coordinator:applySelectionModifierMeta()

	t:eq(candidateReplayBase.columns_order, nil)
	t:eq(coordinator.configurator.columns_order, nil)
end

---@param t testing.T
function test.load_uses_config_persistence_and_updates_modifiers(t)
	local calls = {}
	local coordinator = createCoordinator({inputmode = "4key"}, calls)

	coordinator:load()

	t:tdeq(calls, {
		"load-replay-base",
		"modifiers-added",
		"selection-replay-base",
		"preview-rate:1.25",
	})
end

---@param t testing.T
function test.unload_uses_config_persistence(t)
	local calls = {}
	local coordinator = createCoordinator({inputmode = "4key"}, calls)
	coordinator.configurator.rate = 1.75

	coordinator:unload()

	t:tdeq(calls, {
		"save-replay-base:1.75",
	})
end

return test
