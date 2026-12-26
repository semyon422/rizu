local class = require("class")
local table_util = require("table_util")
local ReplayBase = require("sea.replays.ReplayBase")
local ColumnsOrder = require("sea.chart.ColumnsOrder")
local Settings = require("rizu.config.Settings")

---What the player set up for their next plays. Each play asks createReplayBase() for a replay base of its own,
---so what a play works out, such as the chart's timings or shuffled columns, never comes back here.
---Of the scoring only the hit windows must stay as played for a replay to hit the same notes. The gauge is
---picked apart from them, and the accuracy source is not stored at all: the hits are scored again with it.
---@class rizu.gameplay.ReplayBaseConfigurator : sea.IReplayBaseConfigurator
---@operator call: rizu.gameplay.ReplayBaseConfigurator
---@field modifiers sea.Modifier[]
---@field rate number
---@field rate_type sea.RateType
---@field const boolean
---@field tap_only boolean
---@field custom boolean
---@field columns_order integer[]? nil - unchanged
local ReplayBaseConfigurator = class()

---The fields of a sea.ReplayBase kept here. Timings, gauge and accuracy are in the settings.
local fields = {"modifiers", "rate", "rate_type", "const", "tap_only", "custom", "columns_order"}

---@param settings rizu.config.Config
function ReplayBaseConfigurator:new(settings)
	self.settings = settings
	self:importReplayBase(ReplayBase())
end

---Takes the setup of another replay base, such as a multiplayer room's or the stored play config.
---@param base sea.ChartplayBase|sphere.PlayConfig
function ReplayBaseConfigurator:importReplayBase(base)
	for _, k in ipairs(fields) do
		self[k] = table_util.deepcopy(base[k]) ---@diagnostic disable-line
	end
end

---@param base sea.ReplayBase|sphere.PlayConfig
function ReplayBaseConfigurator:exportReplayBase(base)
	for _, k in ipairs(fields) do
		base[k] = table_util.deepcopy(self[k]) ---@diagnostic disable-line
	end
end

---A replay base for a new play, before the gamemode applies its settings.
---@param input_mode chart.InputMode|string? The chart's, to shuffle or mirror its columns when those toggles are on.
---@return sea.ReplayBase
function ReplayBaseConfigurator:createReplayBase(input_mode)
	local base = ReplayBase()
	self:exportReplayBase(base)
	if not input_mode then
		return base
	end
	local settings = self.settings
	local k = Settings.keys.replay_base
	local order = ColumnsOrder(input_mode, base.columns_order)
	if settings:getBoolean(k.random_columns) then
		order = ColumnsOrder(input_mode):random()
	elseif settings:getBoolean(k.random_sides) then
		order = ColumnsOrder(input_mode):random("left"):random("right")
	end
	if settings:getBoolean(k.mirror_all) then
		order:mirror()
	end
	if settings:getBoolean(k.mirror_left) then
		order:mirror("left")
	end
	if settings:getBoolean(k.mirror_right) then
		order:mirror("right")
	end
	base.columns_order = order:export()
	return base
end

return ReplayBaseConfigurator
