local ChartsRepo = require("sea.chart.repos.ChartsRepo")
local class = require("class")
local Library = require("rizu.library.Library")
local TestChartFactory = require("sea.chart.TestChartFactory")
local FunctionTimer = require("time.FunctionTimer")

---@class rizu.select.TestLibraryFactory
---@operator call: rizu.select.TestLibraryFactory
local TestLibraryFactory = class()

---@class rizu.select.TestChartSeed
---@field chartfile_set_id integer
---@field chartfile_id integer
---@field chartmeta_id integer?
---@field chartdiff_id integer?
---@field id integer?
---@field set_name string?
---@field set_dir string?
---@field chartfile_name string?
---@field path string?
---@field hash string?
---@field index integer?
---@field mode sea.Gamemode?
---@field inputmode string?
---@field rate number?
---@field title string?
---@field artist string?
---@field level number?
---@field difficulty number?

---@class rizu.select.TestScoreSeed
---@field id integer?
---@field chartplay_id integer?
---@field user_id integer?
---@field hash string?
---@field index integer?
---@field modifiers sea.Modifier[]?
---@field rate integer?
---@field mode sea.Gamemode?
---@field accuracy number?
---@field created_at integer?
---@field rating number?

function TestLibraryFactory:new()
	self.tcf = TestChartFactory()
end

local LinuxFilesystem = require("fs.LinuxFilesystem")

function TestLibraryFactory:create()
	local fs = LinuxFilesystem()
	local timer = FunctionTimer(function()
		return 0
	end)
	local lib = Library(fs, fs:getWorkingDirectory(), timer)
	lib.database:load(":memory:")
	lib.chartviewsRepo:setSync(true)

	-- Mock locations so it doesn't try to access filesystem
	lib.locations.load = function() end

	return lib
end

---@param lib rizu.library.Library
---@param data rizu.select.TestChartSeed[]
function TestLibraryFactory:populate(lib, data)
	-- Insert location
	local loc = lib.locationsRepo:selectLocation("charts")
	if not loc then
		loc = lib.locationsRepo:insertLocation({
			path = "charts", name = "test", is_relative = true, is_internal = true,
		})
	end

	for _, entry in ipairs(data) do
		-- Insert chartfile_set if not exists
		local set_id = entry.chartfile_set_id
		local set = lib.database.models.chartfile_sets:find({id = set_id})
		if not set then
			lib.database.models.chartfile_sets:create({
				id = set_id,
				location_id = loc.id,
				name = entry.set_name or ("Set " .. set_id),
				dir = entry.set_dir or ("dir" .. set_id),
				modified_at = 0,
				is_file = false,
			})
		end

		-- Insert chartfile
		local chartfile_id = entry.chartfile_id
		lib.database.models.chartfiles:create({
			id = chartfile_id,
			set_id = set_id,
			name = entry.chartfile_name or ("chart" .. chartfile_id .. ".sph"),
			path = entry.path or ("path" .. chartfile_id),
			hash = entry.hash or ("hash" .. chartfile_id),
			modified_at = 0,
		})

		-- Insert chartmeta
		local chartmeta = self.tcf:createChartmeta(entry)
		if not chartmeta.id or not lib.database.models.chartmetas:find({id = chartmeta.id}) then
			lib.database.models.chartmetas:create(chartmeta)
		end

		-- Insert chartdiff: the list shows the default one, at rate 1
		local chartdiff = self.tcf:createChartdiff(entry)
		chartdiff.rate = entry.rate or 1
		if not chartdiff.id or not lib.database.models.chartdiffs:find({id = chartdiff.id}) then
			ChartsRepo(lib.database.models):createChartdiff(chartdiff)
		end
	end
end

---@param lib rizu.library.Library
---@param data rizu.select.TestScoreSeed
function TestLibraryFactory:createScore(lib, data)
	local chartplay = self.tcf:createChartplay(data)
	return lib.database.models.chartplays:create(chartplay)
end

return TestLibraryFactory
