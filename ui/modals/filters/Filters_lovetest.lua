local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local Filters = require("ui.modals.filters.Filters")
local Localization = require("ui.localization.Localization")
local PopupContainer = require("ui.views.PopupContainer")
local Resources = require("ui.Resources")

local test = {}

---@param t testing.T
function test.gamemode_selection(t)
	if not love.graphics.isActive() then assert(love.window.setMode(1000, 900)) end
	Resources.load()
	local charts = FakeGameApi().charts
	local filters = Filters(charts, PopupContainer(), Localization("en"))
	filters:sync()
	t:assert(88 + filters.form:getAuthoredHeight() <= filters:getAuthoredHeight())
	filters.gamemodes:toggle("catch")
	t:tdeq(charts:getFilterValues("gamemode"), {"catch"})
	charts:clearFilters()
	filters:sync()
	t:tdeq(filters.gamemodes.values, {})
end

return test
