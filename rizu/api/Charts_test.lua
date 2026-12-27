local Charts = require("rizu.api.Charts")
local ChartSelector = require("rizu.select.ChartSelector")
local CollectionSelector = require("rizu.select.CollectionSelector")
local SelectionCoordinator = require("rizu.select.SelectionCoordinator")
local ScoreSelector = require("rizu.select.ScoreSelector")
local TestLibraryFactory = require("rizu.select.TestLibraryFactory")
local FunctionTimer = require("time.FunctionTimer")
local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")

local test = {}

---Two sets: "A" with one chart in packs/one, "B" with two charts in packs/two.
---@return rizu.api.Charts charts
---@return rizu.select.ChartSelector selector
---@return rizu.library.Library library
local function createCharts(coordinator, seeds)
	local tlf = TestLibraryFactory()
	local library = tlf:create()
	tlf:populate(library, seeds or {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "a", title = "A",
			set_dir = "packs/one", inputmode = "4key"},
		{chartfile_set_id = 2, chartfile_id = 2, chartmeta_id = 2, chartdiff_id = 2, hash = "b", title = "B",
			set_dir = "packs/two", inputmode = "7key"},
		{chartfile_set_id = 2, chartfile_id = 3, chartmeta_id = 3, chartdiff_id = 3, hash = "c", title = "B",
			set_dir = "packs/two", inputmode = "7key"},
	})
	local settings = Settings.createConfig(FakeFilesystem())
	settings:setChoice(Settings.keys.select.primary_mode, "chartfile_sets")
	local config_model = {configs = {select = {
		searchMode = "title", selected_filters = {}, filterString = "", lampString = "",
	}, filters = require("sphere.persistence.ConfigModel.filters")}}
	local collection_selector = CollectionSelector(config_model, settings, library)
	local selector = ChartSelector(config_model, settings, library, {}, collection_selector,
		FunctionTimer(function() return 0 end))
	return Charts(selector, coordinator), selector, library
end

---@param t testing.T
function test.lists_and_selection(t)
	local charts, selector, library = createCharts()

	local events = {}
	for _, name in ipairs({"sets_loading", "sets_changed", "charts_changed"}) do
		charts:on(name, function() table.insert(events, name) end)
	end
	local selected ---@type rizu.api.Chart?
	local unsubscribe = charts:on("selection_changed", function(chart) selected = chart end)

	selector.collectionSelector:load()
	selector:load()
	t:eq(events[1], "sets_loading")
	t:eq(events[2], "sets_changed")
	t:eq(events[#events], "charts_changed")
	t:eq(charts:isLoading(), false)
	t:eq(charts:getSetCount(), 2)
	t:eq(charts:getSet(1).loaded, true)
	t:eq(charts:getSet(1).title, "A")
	t:eq(charts:getSet(3), nil)
	t:eq(charts:getSelectedSetIndex(), 1)
	t:eq(charts:getChartCount(), 1)

	charts:moveSet(1)
	t:eq(charts:getSelectedSetIndex(), 2)
	t:eq(charts:getChartCount(), 2)
	t:eq(selected, charts:getSelectedChart())
	t:eq(selected.chartfile_id, 2)

	charts:selectChart(2)
	t:eq(charts:getSelectedChartIndex(), 2)
	t:eq(selected.chartfile_id, 3)

	unsubscribe()
	charts:selectSet(1)
	t:eq(selected.chartfile_id, 3)
	t:eq(charts:getSelectedChart().chartfile_id, 1)

	library:unload()
end

---@param t testing.T
function test.selected_patterns(t)
	local charts, selector, library = createCharts()
	selector.collectionSelector:load()
	selector:load()
	charts:moveSet(1)
	t:eq(charts:getSelectedPatterns(), nil, "nothing until the chart is analyzed")

	-- A chart can have a skillset without any named patterns.
	library.database.models.chartdiffs:update({skillset = "speed"}, {id = 2})
	local skillset_only = assert(charts:getSelectedPatterns())
	t:eq(skillset_only.skillset, "speed")
	t:eq(#skillset_only.patterns, 0, "no patterns without a pattern_1")

	library.database.models.chartdiffs:update({
		skillset = "jacks", pattern_1 = "stream", pattern_2 = "jumpstream",
		pattern_share_1 = 0.8, pattern_share_2 = 0.4, pattern_bpm_1 = 180, pattern_bpm_2 = 170,
	}, {id = 2})
	local patterns = assert(charts:getSelectedPatterns())
	t:eq(patterns.skillset, "jacks")
	t:eq(#patterns.patterns, 2)
	t:eq(patterns.patterns[1].pattern, "stream")
	t:eq(patterns.patterns[2].rank, 2)
	library:unload()
end

---@param t testing.T
function test.random_set_history(t)
	local charts, selector, library = createCharts()
	selector.collectionSelector:load()
	selector:load()

	local picks = {2, 1, 2}
	local random = math.random
	math.random = function() return table.remove(picks, 1) end

	charts:selectRandomSet()
	charts:selectRandomSet()
	charts:selectRandomSet()
	math.random = random
	t:eq(charts:getSelectedSetIndex(), 2)

	charts:undoRandomSet()
	t:eq(charts:getSelectedSetIndex(), 1)
	charts:undoRandomSet()
	t:eq(charts:getSelectedSetIndex(), 2)
	charts:undoRandomSet()
	t:eq(charts:getSelectedSetIndex(), 1)
	charts:undoRandomSet()
	t:eq(charts:getSelectedSetIndex(), 1)

	math.random = function() return 2 end
	charts:selectRandomSet()
	math.random = random
	charts:setSearch("A")
	charts:refresh()
	charts:selectSet(1)
	charts:undoRandomSet()
	t:eq(charts:getSelectedSetIndex(), 1)

	library:unload()
end

---@param t testing.T
function test.filters(t)
	local charts, selector, library = createCharts()
	local changes = 0
	charts:on("filters_changed", function() changes = changes + 1 end)
	selector.collectionSelector:load()
	selector:load()

	t:eq(charts:getActiveFilterCount(), 0)
	t:eq(charts:getYesNoFilter("played"), "any")
	t:tdeq(charts:getFilterValues("original_input_mode"), {})

	charts:setFilterValues("original_input_mode", {"7K"})
	t:tdeq(charts:getFilterValues("original_input_mode"), {"7K"})
	t:eq(charts:getActiveFilterCount(), 1)
	t:eq(changes, 1)
	t:eq(charts:getSetCount(), 1)
	t:eq(charts:getSet(1).title, "B")

	charts:setYesNoFilter("played", "no")
	t:eq(charts:getYesNoFilter("played"), "no")
	t:eq(charts:getActiveFilterCount(), 2)
	charts:setYesNoFilter("played", "any")
	t:eq(charts:getActiveFilterCount(), 1)

	charts:clearFilters()
	t:eq(charts:getActiveFilterCount(), 0)
	t:eq(charts:getSetCount(), 2)

	library:unload()
end

---@param t testing.T
function test.gamemode_filter(t)
	local charts, selector, library = createCharts(nil, {
		{chartfile_set_id = 1, chartfile_id = 1, hash = "a", mode = "mania"},
		{chartfile_set_id = 1, chartfile_id = 2, hash = "b", mode = "taiko"},
		{chartfile_set_id = 2, chartfile_id = 3, hash = "c", mode = "osu"},
	})
	selector.collectionSelector:load()
	selector:load()

	charts:setFilterValues("gamemode", {"taiko"})
	t:eq(charts:getSetCount(), 1)
	t:eq(charts:getChartCount(), 1)
	t:eq(charts:getChart(1).chartmeta_mode, "taiko")
	charts:setFilterValues("gamemode", {"taiko", "osu"})
	t:eq(charts:getSetCount(), 2)
	t:eq(charts:getActiveFilterCount(), 1)
	charts:clearFilters()
	t:tdeq(charts:getFilterValues("gamemode"), {})
	t:eq(charts:getChartCount(), 2)
	library:unload()
end

---@param t testing.T
function test.cached_filter(t)
	local charts, selector, library = createCharts(nil, {
		{chartfile_set_id = 1, chartfile_id = 1, chartmeta_id = 1, chartdiff_id = 1, hash = "a", title = "A",
			set_dir = "packs/one", inputmode = "4key"},
		{chartfile_set_id = 2, chartfile_id = 2, set_dir = "packs/two", set_name = "two", chartfile_name = "b.osu"},
	})
	selector.collectionSelector:load()
	selector:load()
	t:eq(charts:getSetCount(), 2)

	charts:setYesNoFilter("cached", "yes")
	t:eq(charts:getYesNoFilter("cached"), "yes")
	t:eq(charts:getActiveFilterCount(), 1)
	t:eq(charts:getSetCount(), 1)
	t:eq(charts:getSet(1).title, "A")

	charts:setYesNoFilter("cached", "no")
	t:eq(charts:getSetCount(), 1)
	t:eq(charts:getSet(1).set_name, "two")

	library:unload()
end

---@param t testing.T
function test.collections(t)
	local charts, selector, library = createCharts()
	t:tdeq(charts:getCollections(), {})
	t:eq(charts:getSelectedCollection(), nil)

	local changes = 0
	charts:on("collections_changed", function() changes = changes + 1 end)
	selector.collectionSelector:load()
	t:assert(changes > 0)

	local collections = charts:getCollections()
	local labels = {}
	for i, collection in ipairs(collections) do
		labels[i] = collection.kind .. " " .. collection.label .. " " .. collection.count
	end
	t:tdeq(labels, {"library / 2", "collection packs 2", "collection packs/one 1", "collection packs/two 1"})
	t:eq(charts:getCollections(), collections)
	t:eq(charts:getSelectedCollection(), collections[1])

	charts:selectCollection(collections[4])
	t:eq(charts:getSelectedCollection(), collections[4])
	charts:selectCollection(nil)
	t:eq(charts:getSelectedCollection(), collections[1])

	t:eq(charts:getLocationsInCollections(), false)
	changes = 0
	charts:setLocationsInCollections(true)
	t:eq(charts:getLocationsInCollections(), true)
	t:assert(changes > 0)
	t:eq(charts:getCollections()[2].kind, "location")

	library:unload()
end

---@param t testing.T
function test.online_source_lists_the_remote_locations_only(t)
	local synced = 0
	local sync_error ---@type string?
	local charts, selector, library ---@type rizu.api.Charts, rizu.select.ChartSelector, rizu.library.Library
	charts, selector, library = createCharts({syncOnline = function()
		synced = synced + 1
		selector:noDebounceRefresh()
		return sync_error == nil, sync_error
	end})
	-- The same chart as "a", listed by the catalog.
	local location = library.locationsRepo:insertLocation({
		path = "online", name = "online", is_relative = true, is_internal = false, url = "https://cdn.test",
	})
	local set = library.database.models.chartfile_sets:create({
		location_id = location.id, name = "Online A", dir = "osu_ranked", modified_at = 0, is_file = false,
	})
	library.database.models.chartfiles:create({set_id = set.id, name = "a.osu", hash = "a", modified_at = 0})
	library.locations:selectLocations()

	selector.collectionSelector:load()
	selector:load()
	t:eq(charts:getSource(), "local")
	t:eq(charts:getSetCount(), 2)

	local events = {}
	charts:on("source_changed", function() table.insert(events, charts:getSource()) end)
	charts:setSource("online")
	t:eq(synced, 1)
	t:tdeq(events, {"online", "online"})
	t:eq(charts:isLoading(), false)
	t:eq(charts:getSetCount(), 1)
	local chart = charts:getSelectedChart()
	t:eq(chart.hash, "a")
	t:eq(chart.location_url, "https://cdn.test")
	t:eq(charts:canPlaySelectedChart(), true)
	t:eq(charts:getOnlineError(), nil)

	charts:setSource("local")
	t:eq(charts:getSetCount(), 2)
	t:eq(synced, 1)

	-- A catalog that cannot be downloaded leaves what is known listed, with the reason.
	sync_error = "HTTP 503"
	charts:setSource("online")
	t:eq(charts:getOnlineError(), "HTTP 503")
	t:eq(charts:getSetCount(), 1)

	library:unload()
end

---@param t testing.T
function test.playlists_and_folder_collections(t)
	local charts, selector, library = createCharts()
	local scores = ScoreSelector(selector.configModel, selector.settings, library, {}, {}, selector.state)
	local coordinator = SelectionCoordinator(selector, scores, selector.collectionSelector, {}, {})
	selector.collectionSelector:load()
	coordinator:load()

	local folders = charts:getCollections()
	charts:selectCollection(folders[3])
	local selected = assert(charts:getSelectedChart())
	local changes = 0
	charts:on("playlists_changed", function() changes = changes + 1 end)
	t:eq(charts:createPlaylist("  "), nil)
	local id = assert(charts:createPlaylist("packs/one"))
	t:eq(charts:createPlaylist("packs/one"), nil)
	t:eq(charts:addChartdiffToPlaylist(id + 1, 3), false)
	t:eq(charts:addChartdiffToPlaylist(id, 99), false)
	t:assert(charts:addChartdiffToPlaylist(id, 3))
	t:eq(charts:addChartdiffToPlaylist(id, 3), false)
	t:eq(changes, 2)
	t:eq(charts:getSelectedChart(), selected)
	t:eq(charts:getCollections(), folders)
	t:eq(charts:getPlaylists()[1].count, 1)

	-- The folder and playlist have the same name but no chart difficulties in common.
	selector:selectPlaylist(id)
	charts:selectPlaylist(id)
	t:eq(changes, 3, "a game selection reaches the UI once, even if the UI selects it again")
	t:eq(charts:getSetCount(), 0)
	t:eq(assert(charts:getSelectedCollection()).path, "packs/one")
	charts:selectPlaylist(nil)
	t:eq(charts:getSetCount(), 1)
	t:eq(assert(charts:getSelectedChart()).chartdiff_id, 1)
	charts:selectPlaylist(id)
	charts:selectCollection(nil)
	t:eq(charts:getSetCount(), 1)
	t:eq(charts:getChartCount(), 1)
	t:eq(assert(charts:getSelectedChart()).chartdiff_id, 3)
	local other = assert(charts:createPlaylist("A"))
	t:eq(charts:getPlaylists()[1].id, other)
	t:eq(assert(charts:getSelectedPlaylist()).id, id, "the id survives a change in list order")
	t:assert(charts:removePlaylist(other))
	charts:setLocationsInCollections(true)
	t:eq(assert(charts:getSelectedPlaylist()).id, id)
	t:assert(charts:removeChartdiffFromPlaylist(id, 3))
	t:eq(charts:getSetCount(), 0)
	t:eq(charts:getSelectedChart(), nil)
	t:assert(charts:addChartdiffToPlaylist(id, 2))
	t:eq(assert(charts:getSelectedChart()).chartdiff_id, 2)
	t:assert(charts:removePlaylist(id))
	t:eq(charts:getSelectedPlaylist(), nil)
	t:eq(charts:getSetCount(), 2)
	t:eq(#library.database.db:query("SELECT * FROM playlist_chartdiffs"), 0)
	library:unload()
end

return test
