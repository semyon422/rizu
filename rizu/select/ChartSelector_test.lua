local ChartSelector = require("rizu.select.ChartSelector")
local ScoreSelector = require("rizu.select.ScoreSelector")
local TestLibraryFactory = require("rizu.select.TestLibraryFactory")
local FunctionTimer = require("time.FunctionTimer")
local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")

local test = {}

local tlf = TestLibraryFactory()
local timer = FunctionTimer(function()
	return 0
end)

local function createSettings()
	local settings = Settings.createConfig(FakeFilesystem())
	local keys = Settings.keys
	settings:setChoice(keys.select.primary_mode, "chartfile_sets")
	settings:setChoice(keys.select.secondary_mode, "chartmetas")
	settings:setChoice(keys.select.diff_column, "osu_diff")
	settings:setNumber(keys.gameplay.rating_hit_timing_window, 0.05)
	return settings
end

local function createMockConfigModel()
	return {
		configs = {
			settings = {
				select = {
					locations_in_collections = false,
					primary_mode = "chartfile_sets",
					secondary_mode = "chartmetas",
					diff_column = "osu_diff"
				},
				gameplay = {
					ratingHitTimingWindow = 0.05
				}
			},
			select = {
				searchMode = "title",
				collection = "",
				location_id = 0,
				sortFunction = "title",
				selected_filters = {},
				filterString = "",
				lampString = "",
				scoreSourceName = "local",
				scoreFilterName = "all",
				chartfile_set_id = 1,
				chartfile_id = 1,
				chartmeta_id = 1,
				chartdiff_id = 1
			},
			filters = {
				notechart = {},
				score = {{name = "all"}}
			}
		}
	}
end

---@param t testing.T
function test.library_lists_charts_from_all_modes(t)
	local library = tlf:create()
	tlf:populate(library, {
		{chartfile_set_id = 1, chartfile_id = 1, hash = "h1", mode = "taiko"},
		{chartfile_set_id = 1, chartfile_id = 2, hash = "h2", mode = "mania"},
		{chartfile_set_id = 2, chartfile_id = 3, hash = "h3", mode = "osu"},
	})
	local selector = ChartSelector(createMockConfigModel(), createSettings(), library, {}, {getSelectedItem = function() end}, timer)
	selector:load()
	t:eq(selector.stores[1]:count(), 2)
	t:eq(selector.stores[2]:count(), 2)
	t:eq(selector.chartview.chartmeta_mode, "taiko")
	library:unload()
end

---@param t testing.T
function test.scrolling(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, set_name = "Set 1", hash = "h1"},
		{chartfile_set_id = 2, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, set_name = "Set 2", hash = "h2"},
		{chartfile_set_id = 3, chartfile_id = 3, chartmeta_id = 3, chartdiff_id = 3, set_name = "Set 3", hash = "h3"}
	}
	local configModel = createMockConfigModel()
	local library = tlf:create()
	tlf:populate(library, charts)
	
	local fs = {read = function() end, getInfo = function() end}

	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	chartSelector:load()

	t:eq(chartSelector.state.levels[1].index, 1)
	t:eq(chartSelector.state.levels[1].id, 1)

	chartSelector:scrollLevel(1, 1)
	t:eq(chartSelector.state.levels[1].index, 2)
	t:eq(chartSelector.state.levels[1].id, 2)
	t:eq(chartSelector.chartview.chartfile_id, 2)

	chartSelector:scrollLevel(1, 1)
	t:eq(chartSelector.state.levels[1].index, 3)
	t:eq(chartSelector.state.levels[1].id, 3)
	t:eq(chartSelector.chartview.chartfile_id, 3)

	-- Scroll back
	chartSelector:scrollLevel(1, -1)
	t:eq(chartSelector.state.levels[1].index, 2)
	t:eq(chartSelector.state.levels[1].id, 2)

	library:unload()
end

function test.chart_navigation(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h_nav_1", index = 1},
		{chartfile_set_id = 1, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "h_nav_2", index = 1},
		{chartfile_set_id = 1, chartfile_id = 3, chartmeta_id = 3, chartdiff_id = 3, hash = "h_nav_3", index = 1}
	}
	local configModel = createMockConfigModel()
	local library = tlf:create()
	tlf:populate(library, charts)
	
	local fs = {read = function() end, getInfo = function() end}

	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	chartSelector:load()

	t:eq(chartSelector.state.levels[2].index, 1)
	t:eq(chartSelector.state.levels[2].id, 1)

	chartSelector:scrollLevel(2, 1)
	t:eq(chartSelector.state.levels[2].index, 2)
	t:eq(chartSelector.state.levels[2].id, 2)
	t:eq(chartSelector.chartview.chartfile_id, 2)

	chartSelector:scrollLevel(2, 1)
	t:eq(chartSelector.state.levels[2].index, 3)
	t:eq(chartSelector.state.levels[2].id, 3)
	t:eq(chartSelector.chartview.chartfile_id, 3)

	-- Scroll back
	chartSelector:scrollLevel(2, -1)
	t:eq(chartSelector.state.levels[2].index, 2)
	t:eq(chartSelector.state.levels[2].id, 2)

	library:unload()
end

---@param t testing.T
function test.difficulty_sort_lists_charts_ungrouped(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h_ug_1", index = 1, osu_diff = 1, rate = 1},
		{chartfile_set_id = 1, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "h_ug_2", index = 1, osu_diff = 3, rate = 1},
		{chartfile_set_id = 2, chartfile_id = 3, chartmeta_id = 3, chartdiff_id = 3, hash = "h_ug_3", index = 1, osu_diff = 2, rate = 1},
		{chartfile_set_id = 2, chartfile_id = 4, chartmeta_id = 4, chartdiff_id = 4, hash = "h_ug_4", index = 1, osu_diff = 4, rate = 1},
	}
	local library = tlf:create()
	tlf:populate(library, charts)

	local fs = {read = function() end, getInfo = function() end}
	local settings = createSettings()
	settings:setString(Settings.keys.select.sort_function, "difficulty")

	local chartSelector = ChartSelector(createMockConfigModel(), settings, library, fs, {getSelectedItem = function() end}, timer)
	chartSelector:load()

	local store = chartSelector.stores[1]
	t:eq(store:count(), 4)
	for i, chartfile_id in ipairs({1, 3, 2, 4}) do
		t:eq(store:get(i).chartfile_id, chartfile_id)
	end
	t:eq(chartSelector.stores[2]:count(), 1)

	chartSelector:scrollLevel(1, 1)
	t:eq(chartSelector.chartview.chartfile_id, 3)

	settings:setString(Settings.keys.select.sort_function, "title")
	chartSelector:noDebounceRefresh()
	t:eq(store:count(), 2)

	library:unload()
end

---@param t testing.T
function test.duplicate_chartmeta_restores_by_chartfile(t)
	local charts = {
		{
			chartfile_set_id = 1,
			chartfile_id = 1,
			chartmeta_id = 10,
			chartdiff_id = 20,
			hash = "duplicate_hash",
			index = 1,
			chartfile_name = "duplicate_1.osu",
		},
		{
			chartfile_set_id = 1,
			chartfile_id = 2,
			chartmeta_id = 10,
			chartdiff_id = 20,
			hash = "duplicate_hash",
			index = 1,
			chartfile_name = "duplicate_2.osu",
		},
		{
			chartfile_set_id = 1,
			chartfile_id = 3,
			chartmeta_id = 10,
			chartdiff_id = 20,
			hash = "duplicate_hash",
			index = 1,
			chartfile_name = "duplicate_3.osu",
		},
	}
	local configModel = createMockConfigModel()
	local library = tlf:create()
	tlf:populate(library, charts)

	local fs = {read = function() end, getInfo = function() end}

	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	chartSelector:load()

	t:eq(chartSelector.stores[2]:count(), 3)

	chartSelector:scrollLevel(2, 1)
	t:eq(chartSelector.state.levels[2].index, 2)
	t:eq(chartSelector.chartview.chartfile_id, 2)
	t:eq(chartSelector.chartview.chartmeta_id, 10)

	chartSelector:pullLevel(2)
	t:eq(chartSelector.state.levels[2].index, 2)
	t:eq(chartSelector.chartview.chartfile_id, 2)

	library:unload()
end

---@param t testing.T
function test.filter_changes_refresh_without_debounce(t)
	local library = tlf:create()
	local selector = ChartSelector(createMockConfigModel(), createSettings(), library, {}, {
		getSelectedItem = function() end,
	}, timer)
	local refreshed = 0
	selector.noDebounceRefresh = function()
		refreshed = refreshed + 1
	end

	selector.filterModel:setValues("format", {"osu"})
	t:eq(refreshed, 0)
	selector.filterModel:commit()
	t:eq(refreshed, 1)
	selector.filterModel:clearFilters()
	t:eq(refreshed, 2)
	library:unload()
end

function test.primary_items_loading_event(t)
	local library = tlf:create()
	local chartSelector = ChartSelector(createMockConfigModel(), createSettings(), library, {}, {getSelectedItem = function() end}, timer)
	local events = {}
	chartSelector:onChanged(function(event)
		events[#events + 1] = event.type
	end)

	chartSelector:load()

	t:teq(events, {"playlists_changed", "primary_items_loading", "primary_items_updated", "chartview_changed"})
	library:unload()
end

function test.chartview_event(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h1", index = 1},
		{chartfile_set_id = 1, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "h2", index = 1}
	}
	local configModel = createMockConfigModel()
	local library = tlf:create()
	tlf:populate(library, charts)
	
	local fs = {read = function() end, getInfo = function() end}

	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	
	local chartviewEvents = 0
	chartSelector:onChanged(function(event)
		if event.type == "chartview_changed" then
			chartviewEvents = chartviewEvents + 1
		end
	end)

	chartSelector:load()
	-- load calls refresh, which calls pullLevel, which also triggers selection event -> pullLevel again
	t:eq(chartviewEvents, 2)

	chartSelector:scrollLevel(2, 1)
	-- scrollLevel calls setChartview
	-- it also calls setSelection(2, ...) which triggers receive -> push setSelection(1, ...)
	-- setSelection(1, ...) if it triggers, might trigger pullLevel again.
	-- But in this test, level 1 index remains same, so no extra pullLevel.
	t:eq(chartviewEvents, 3)

	library:unload()
end

---@param t testing.T
function test.unloaded_row_is_selected_once_its_page_loads(t)
	local library = tlf:create()
	local fs = {read = function() end, getInfo = function() end}
	local chartSelector = ChartSelector(createMockConfigModel(), createSettings(), library, fs,
		{getSelectedItem = function() end}, timer)
	chartSelector:load()
	local loaded = {chartfile_id = 1, loaded = true}
	chartSelector:setChartview(loaded)
	chartSelector:isChanged()
	local events = {}
	chartSelector:onChanged(function(event)
		table.insert(events, event.type)
	end)

	local row = {chartfile_id = 2, loaded = false}
	chartSelector:setChartview(row)
	t:eq(chartSelector.chartview, loaded)
	t:eq(chartSelector:isChanged(), false)
	t:tdeq(events, {})

	chartSelector.state:setSelection(2, 5, 2)
	events = {}
	chartSelector.stores[2]:emitChanged({type = "list_items_loaded", first = 1, last = 4})
	t:eq(chartSelector.chartview, loaded)
	row.loaded = true
	chartSelector.stores[2]:emitChanged({type = "list_items_loaded", first = 1, last = 64})
	t:eq(chartSelector.chartview, row)
	t:eq(chartSelector.pending_chartview, nil)
	t:eq(chartSelector:isChanged(), true)
	t:tdeq(events, {"chartview_changed"})

	-- A row the library no longer has stays unloaded after its page loads.
	chartSelector:setChartview({chartfile_id = 3, loaded = false})
	chartSelector.stores[2]:emitChanged({type = "list_items_loaded", first = 1, last = 64})
	t:eq(chartSelector.chartview, nil)

	library:unload()
end

---@param t testing.T
function test.playable_chartview_requires_metadata_and_location(t)
	local configModel = createMockConfigModel()
	local library = tlf:create()
	local fs = {read = function() end, getInfo = function() end}
	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)

	t:eq(chartSelector:isPlayableChartview({chartfile_id = 1, chartmeta_id = 0}), false)
	t:eq(chartSelector:isPlayableChartview({
		chartfile_id = 1,
		chartmeta_id = 1,
		hash = "h",
		index = 1,
		inputmode = "4key",
		location_path = "charts/a.osu",
	}), true)

	library:unload()
end

---@param t testing.T
function test.chart_exists_caches_result_until_chartview_changes(t)
	local configModel = createMockConfigModel()
	local library = tlf:create()
	library:setSync(true)
	local checked_paths = {}
	local fs = {
		read = function()
			error("chartExists must not read chart contents")
		end,
		getInfo = function(_, path)
			checked_paths[#checked_paths + 1] = path
			return (path == "charts/a.osu" or path == "charts/song.ifs") and {type = "file"} or nil
		end,
	}
	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)

	---@diagnostic disable-next-line: missing-fields
	chartSelector:setChartview({location_path = "charts/a.osu"})
	t:eq(chartSelector:chartExists(), true)
	t:eq(chartSelector:chartExists(), true)
	t:tdeq(checked_paths, {"charts/a.osu"})

	checked_paths = {}
	---@diagnostic disable-next-line: missing-fields
	chartSelector:setChartview({location_path = "charts/song.ifs/29078/29078.1"})
	t:eq(chartSelector:chartExists(), true)
	t:eq(chartSelector:chartExists(), true)
	t:tdeq(checked_paths, {"charts/song.ifs"})

	checked_paths = {}
	---@diagnostic disable-next-line: missing-fields
	chartSelector:setChartview({location_path = "charts/missing.osu"})
	t:eq(chartSelector:chartExists(), false)
	t:eq(chartSelector:chartExists(), false)
	t:tdeq(checked_paths, {"charts/missing.osu"})

	library:unload()
end

---@param t testing.T
function test.provisional_chartview_does_not_load_chart(t)
	local configModel = createMockConfigModel()
	local library = tlf:create()
	local fs = {read = function() end, getInfo = function() end}
	local chartSelector = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	local load_called = false
	chartSelector.chartLoader = {
		loadChart = function()
			load_called = true
		end,
	}
	chartSelector.chartview = {chartfile_id = 1}

	t:eq(chartSelector:loadChart(), nil)
	t:eq(load_called, false)

	library:unload()
end

---@param t testing.T
function test.find_chartmeta_ignores_current_selection_modes(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h1", index = 1},
		{chartfile_set_id = 2, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "target", index = 1},
	}
	local configModel = createMockConfigModel()
	local settings = createSettings()
	settings:setChoice(Settings.keys.select.primary_mode, "chartdiffs")
	settings:setChoice(Settings.keys.select.secondary_mode, "chartplays")
	local library = tlf:create()
	tlf:populate(library, charts)

	local fs = {read = function() end, getInfo = function() end}
	local chartSelector = ChartSelector(configModel, settings, library, fs, {getSelectedItem = function() end}, timer)
	chartSelector.config = configModel.configs.select

	local found
	chartSelector:onChanged(function(event)
		if event.type == "chartmeta_found" then
			found = event
		end
	end)

	chartSelector:findChartmeta("target", 1)

	t:tdeq(found, {type = "chartmeta_found", hash = "target", index = 1})
	t:eq(chartSelector.stores[1].mode, "chartmetas")
	t:eq(chartSelector.stores[2].mode, "chartmetas")
	t:eq(chartSelector.chartview.chartmeta_id, 2)
	t:eq(chartSelector.chartview.hash, "target")
	t:eq(chartSelector.config.chartmeta_id, 2)

	library:unload()
end

---@param t testing.T
function test.update_lamps_keeps_the_rows(t)
	local library = tlf:create()
	tlf:populate(library, {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, set_name = "Set 1", hash = "h1", index = 1},
		{chartfile_set_id = 2, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, set_name = "Set 2", hash = "h2", index = 1},
	})
	local settings = createSettings()
	settings:setString(Settings.keys.select.lamp_string, "acc<20")
	local chartSelector = ChartSelector(createMockConfigModel(), settings, library, {}, {getSelectedItem = function() end}, timer)
	chartSelector:load()

	local sets, charts = chartSelector.stores[1], chartSelector.stores[2]
	local set1 = assert(sets:get(sets:indexof({chartfile_set_id = 1})))
	local set2 = assert(sets:get(sets:indexof({chartfile_set_id = 2})))
	local chartview = assert(chartSelector.chartview)
	t:eq(chartview.chartfile_set_id, 1)
	t:eq(set1.lamp, false)
	t:eq(assert(charts:get(1)).lamp, false)

	tlf:createScore(library, {id = 101, hash = "h1", index = 1, accuracy = 0.01, created_at = 1})
	local generation = sets.generation
	chartSelector:updateLamps()

	t:eq(sets.generation, generation)
	t:eq(chartSelector.chartview, chartview)
	t:eq(set1.lamp, true)
	t:eq(set2.lamp, false)
	t:eq(assert(charts:get(1)).lamp, true)
	t:eq(chartview.lamp, true)

	library:unload()
end

function test.score_navigation(t)
	local charts = {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h1", index = 1}
	}
	local configModel = createMockConfigModel()
	local library = tlf:create()
	tlf:populate(library, charts)
	
	-- Insert scores
	tlf:createScore(library, {id = 101, hash = "h1", index = 1, accuracy = 0.9, created_at = 1, rating = 300})
	tlf:createScore(library, {id = 102, hash = "h1", index = 1, accuracy = 0.95, created_at = 2, rating = 200})
	tlf:createScore(library, {id = 103, hash = "h1", index = 1, accuracy = 1.0, created_at = 3, rating = 100})

	local fs = {read = function() end, getInfo = function() end}
	local onlineModel = {authManager = {sea_client = {connected = false}}}
	local replayBase = {}

	local chartModel = ChartSelector(configModel, createSettings(), library, fs, {getSelectedItem = function() end}, timer)
	local scoreSelector = ScoreSelector(configModel, createSettings(), library, onlineModel, replayBase, chartModel.state)
	
	-- Wire them up like SelectionCoordinator would
	chartModel.state:onChanged(function(event)
		if event.type == "selection_changed" and event.level == 2 then
			scoreSelector:setChart(chartModel.chartview)
		end
	end)

	chartModel:load()
	scoreSelector:setChart(chartModel.chartview)

	-- Default selection should be the latest score (highest ID), which is 103
	t:eq(chartModel.state.chartplayIndex, 3)
	t:eq(chartModel.state.chartplayId, 103)

	scoreSelector:scrollScore(-1)
	t:eq(chartModel.state.chartplayIndex, 2)
	t:eq(chartModel.state.chartplayId, 102)
	t:eq(scoreSelector.chartplay.id, 102)

	scoreSelector:scrollScore(-1)
	t:eq(chartModel.state.chartplayIndex, 1)
	t:eq(chartModel.state.chartplayId, 101)
	t:eq(scoreSelector.chartplay.id, 101)

	-- Scroll forward
	scoreSelector:scrollScore(1)
	t:eq(chartModel.state.chartplayId, 102)

	library:unload()
end

---@param t testing.T
function test.chart_exists_async_ignores_old_selection(t)
	local library = tlf:create()
	local selector = ChartSelector(createMockConfigModel(), createSettings(), library, {}, {getSelectedItem = function() end}, timer)
	local waiting = {}
	selector.check_chart_exists = function()
		waiting[#waiting + 1] = coroutine.running()
		return coroutine.yield()
	end
	selector:setChartview({location_path = "old"})
	t:eq(selector:chartExists(), false)
	t:eq(selector:chartExists(), false)
	t:eq(#waiting, 1)
	selector:setChartview({location_path = "new"})
	t:eq(selector:chartExists(), false)
	t:assert(coroutine.resume(waiting[1], true))
	t:eq(selector:chartExists(), false)
	t:assert(coroutine.resume(waiting[2], true))
	t:eq(selector:chartExists(), true)
	-- The next chart keeps the last answer until its own check is done.
	selector:setChartview({location_path = "missing"})
	t:eq(selector:chartExists(), true)
	t:assert(coroutine.resume(waiting[3], false))
	t:eq(selector:chartExists(), false)
	library:unload()
end

---@param t testing.T
function test.chart_of_a_remote_location_is_playable_before_it_is_downloaded(t)
	local library = tlf:create()
	library:setSync(true)
	local fs = {getInfo = function() error("the file is not looked for") end}
	local chartSelector = ChartSelector(createMockConfigModel(), createSettings(), library, fs,
		{getSelectedItem = function() end}, timer)

	---@diagnostic disable-next-line: missing-fields
	chartSelector:setChartview({location_path = "online/a.osu", location_url = "https://cdn.test"})
	t:eq(chartSelector:chartExists(), true)

	library:unload()
end

---@param t testing.T
function test.filter_change_during_refresh_is_not_lost(t)
	local library = tlf:create()
	tlf:populate(library, {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "h_4k", index = 1, inputmode = "4key"},
		{chartfile_set_id = 2, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "h_7k", index = 1, inputmode = "7key"},
	})
	local selector = ChartSelector(createMockConfigModel(), createSettings(), library, {}, {getSelectedItem = function() end}, timer)
	selector:load()
	t:eq(selector.stores[1]:count(), 2)

	-- Queries wait like the worker does, until resumed.
	local queryAsync = library.queryAsync
	---@type thread?
	local paused
	library.queryAsync = function(self, params)
		local result = queryAsync(self, params)
		paused = coroutine.running()
		coroutine.yield()
		return result
	end

	local filterModel = selector.filterModel
	filterModel:setInputModes("original input mode", {"7K"})
	filterModel:commit()
	local first = assert(paused)
	filterModel:setInputModes("original input mode", {"4K"})
	filterModel:commit()

	coroutine.resume(first)
	t:ne(paused, first, "the refresh for the latest filters is still queued")
	coroutine.resume(assert(paused))

	t:eq(selector.stores[1]:count(), 1)
	t:eq(selector.stores[1]:get(1).chartfile_set_id, 1)
	library:unload()
end

return test
