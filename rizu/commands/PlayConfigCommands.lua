local Settings = require("rizu.config.Settings")
local ColumnsOrder = require("sea.chart.ColumnsOrder")

---@return rizu.command.Fuzzy.Candidate[] choices
local function getBooleanChoices()
	return {
		{title = "Enabled", value = true},
		{title = "Disabled", value = false},
	}
end

---@param game rizu.game.GameController
local function updateReplayBase(game)
	game.multiplayerModel.client:updateReplayBase()
end

---@param timeRateModel sphere.TimeRateModel
---@return rizu.command.Fuzzy.Candidate[] choices
local function getRateTypeChoices(timeRateModel)
	---@type rizu.command.Fuzzy.Candidate[]
	local choices = {}
	for _, rate_type in ipairs(timeRateModel.types) do
		table.insert(choices, {
			title = rate_type,
			value = rate_type,
		})
	end
	return choices
end

---@param game rizu.game.GameController
---@return sea.ColumnsOrder columns_order
local function getColumnsOrder(game)
	local configurator = game.replayBaseConfigurator
	local inputMode = game.modifierCoordinator.state.inputMode
	return ColumnsOrder(inputMode, configurator.columns_order)
end

---@param game rizu.game.GameController
---@param columns_order sea.ColumnsOrder
local function setColumnsOrder(game, columns_order)
	game.replayBaseConfigurator.columns_order = columns_order:export()
	updateReplayBase(game)
end

---@param game rizu.game.GameController
---@return rizu.command.Command[]
return function(game)
	return {
		{
			id = "global.rate",
			title = "Gameplay: Set Playback Rate",
			description = "Sets the playback rate of the music",
			arguments = {
				{
					name = "rate",
					type = "number",
					prompt = "Enter Playback Rate:",
					validate = function(val)
						local num = tonumber(val)
						if not num then
							return false, "Must be a valid number"
						end

						local range = game.timeRateModel.range[game.replayBaseConfigurator.rate_type]
						if range and (num < range[1] or num > range[2]) then
							return false, ("Rate must be between %s and %s"):format(range[1], range[2])
						end
						return true
					end,
				},
			},
			callback = function(args)
				game.timeRateModel:set(args.rate)
			end,
		},
		{
			id = "play_config.set_auto_timings",
			title = "Play Config: Set Auto Timings",
			description = "Enables or disables automatic timing selection",
			arguments = {
				{
					name = "enabled",
					type = "boolean",
					prompt = "Auto timings:",
					choices = getBooleanChoices(),
				},
			},
			callback = function(args)
				game.settings:setBoolean(Settings.keys.replay_base.auto_timings, args.enabled)
				updateReplayBase(game)
			end,
		},
		{
			id = "play_config.set_rate_type",
			title = "Play Config: Set Rate Type",
			description = "Changes the replay base rate type",
			arguments = {
				{
					name = "rate_type",
					type = "string",
					prompt = "Select rate type:",
					choices = function()
						return getRateTypeChoices(game.timeRateModel)
					end,
				},
			},
			callback = function(args)
				game.timeRateModel:setType(args.rate_type)
				updateReplayBase(game)
			end,
		},
		{
			id = "play_config.set_tap_only",
			title = "Play Config: Set Tap Only",
			description = "Enables or disables tap-only behavior",
			arguments = {
				{
					name = "enabled",
					type = "boolean",
					prompt = "Tap only:",
					choices = getBooleanChoices(),
				},
			},
			callback = function(args)
				game.replayBaseConfigurator.tap_only = args.enabled
				updateReplayBase(game)
			end,
		},
		{
			id = "play_config.set_const",
			title = "Play Config: Set Const",
			description = "Enables or disables const mode",
			arguments = {
				{
					name = "enabled",
					type = "boolean",
					prompt = "Const:",
					choices = getBooleanChoices(),
				},
			},
			callback = function(args)
				game.replayBaseConfigurator.const = args.enabled
				updateReplayBase(game)
			end,
		},
		{
			id = "play_config.set_custom",
			title = "Play Config: Set Custom",
			description = "Enables or disables custom mode",
			arguments = {
				{
					name = "enabled",
					type = "boolean",
					prompt = "Custom:",
					choices = getBooleanChoices(),
				},
			},
			callback = function(args)
				game.replayBaseConfigurator.custom = args.enabled
				updateReplayBase(game)
			end,
		},
		{
			id = "play_config.columns_reset",
			title = "Columns: Reset Order",
			description = "Resets the column order",
			callback = function()
				local columns_order = getColumnsOrder(game)
				columns_order:import()
				setColumnsOrder(game, columns_order)
			end,
		},
		{
			id = "play_config.columns_mirror",
			title = "Columns: Mirror",
			description = "Mirrors the column order",
			callback = function()
				setColumnsOrder(game, getColumnsOrder(game):mirror())
			end,
		},
		{
			id = "play_config.columns_shift",
			title = "Columns: Shift",
			description = "Shifts the column order",
			arguments = {
				{
					name = "amount",
					type = "number",
					prompt = "Shift amount:",
				},
			},
			callback = function(args)
				setColumnsOrder(game, getColumnsOrder(game):shift(args.amount))
			end,
		},
		{
			id = "play_config.columns_bracketswap",
			title = "Columns: Bracketswap",
			description = "Applies bracketswap column order",
			callback = function()
				setColumnsOrder(game, getColumnsOrder(game):bracketswap())
			end,
		},
		{
			id = "play_config.columns_random",
			title = "Columns: Randomize",
			description = "Randomizes the column order",
			arguments = {
				{
					name = "mode",
					type = "string",
					prompt = "Randomize mode:",
					choices = {
						{title = "All", value = ""},
						{title = "Left", value = "left"},
						{title = "Right", value = "right"},
					},
				},
			},
			callback = function(args)
				local mode = args.mode ~= "" and args.mode or nil
				setColumnsOrder(game, getColumnsOrder(game):random(mode))
			end,
		},
	}
end
