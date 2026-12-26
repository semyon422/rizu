---@class sphere.SelectConfig
---@field collection string?
---@field location_id integer?
---@field playlist_id integer?
---@field filterName string
---@field filterString string
---@field lampString string
---@field scoreFilterName string
---@field scoreSourceName string
---@field sortFunction string
---@field chartplay_id integer?
---@field selected_chartplay_id integer?
---@field selected_filters sphere.SelectedFilters
---@field searchMode string
---@field chartfile_set_id integer?
---@field chartfile_id integer?
---@field chartmeta_id integer?
---@field chartdiff_id integer?
---@field online boolean The charts of the remote catalog are listed instead of the local ones.

---@alias sphere.SelectedFilters {[string]: {[string]: boolean?}}

local _select = {
	collection = nil,
	playlist_id = nil,
	online = false,
	location_id = nil,
	chartdiff_id = 1,
	chartmeta_id = 1,
	chartfile_id = 1,
	chartfile_set_id = 1,
	chartplay_id = 1,
	selected_chartplay_id = 1,
	searchMode = "filter",
	judgements = "soundsphere",
	scoreFilterName = "No filter",
	scoreSourceName = "local",
	filterName = "No filter",
	filterString = "",
	lampString = "",
	sortFunction = "title",
	selected_filters = {},
}

return _select
