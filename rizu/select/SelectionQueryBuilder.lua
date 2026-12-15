local class = require("class")
local table_util = require("table_util")
local Settings = require("rizu.config.Settings")

---@class rizu.select.SelectionQueryBuilder
---@operator call: rizu.select.SelectionQueryBuilder
local SelectionQueryBuilder = class()

---@alias rizu.select.SelectionQueryParams rizu.library.ChartviewsRepo.QueryParams

---@param settings rizu.config.Config
---@param sortModel rizu.select.SortModel
---@param searchModel rizu.select.SearchModel
---@param filterModel rizu.select.FilterModel
function SelectionQueryBuilder:new(settings, sortModel, searchModel, filterModel)
	self.settings = settings
	self.sortModel = sortModel
	self.searchModel = searchModel
	self.filterModel = filterModel
end

---The primary mode setting, or one row per chart when the sort is ungrouped.
---@return rizu.library.ChartviewsRepo.Mode
function SelectionQueryBuilder:getPrimaryMode()
	local keys = Settings.keys.select
	---@type rizu.library.ChartviewsRepo.Mode
	local primary_mode = self.settings:getChoice(keys.primary_mode)
	local is_grouped = primary_mode == "chartfile_sets" or primary_mode == "chartfiles"
	if is_grouped and self.sortModel.ungrouped[self.settings:getString(keys.sort_function)] then
		return "chartmetas"
	end
	return primary_mode
end

---@param config sphere.SelectConfig The 'select' config from configModel
---@param collectionItem rizu.library.Collections.TreeNode? Current collection item
---@param remote_location_ids integer[]? The locations whose charts are listed only while `config.online`.
---@return rizu.select.SelectionQueryParams params
function SelectionQueryBuilder:build(config, collectionItem, remote_location_ids)
	local keys = Settings.keys.select
	---@type rizu.select.SelectionQueryParams
	local params = {}

	local primary_mode = self:getPrimaryMode()
	---@type rizu.library.ChartviewsRepo.Mode
	local secondary_mode = self.settings:getChoice(keys.secondary_mode)

	-- Sorting
	local order = self.sortModel:getOrder(self.settings:getString(keys.sort_function))

	params.order = table_util.copy(order)
	table.insert(params.order, "chartmeta_id")

	-- Conditions (Search & Filters)
	local where, lamp = self.searchModel:getConditions()
	table_util.append(where, self.filterModel.combined_filters)
	table.insert(where, {"or", chartmeta_mode = "mania", chartmeta_id__isnull = true})

	-- Collection Filtering
	if collectionItem then
		local path = collectionItem.path
		if path then
			where.set_dir__startswith = path
		end
		where.location_id = collectionItem.location_id
	end

	-- Online charts and the charts on this computer are listed apart: many players have both copies of a chart.
	if config.online then
		where.location_id__in = remote_location_ids or {}
	elseif remote_location_ids and remote_location_ids[1] then
		where.location_id__notin = remote_location_ids
	end

	params.where = where
	params.lamp = lamp
	params.difficulty = self.settings:getChoice(keys.diff_column)
	params.primary_mode = primary_mode
	params.secondary_mode = secondary_mode

	return params
end

return SelectionQueryBuilder
