local UserActivityGraph = require("sea.activity.UserActivityGraph")
local Timezone = require("sea.activity.Timezone")

local test = {}

---@param t testing.T
function test.year_activity(t)
	local timezone = Timezone(4, 30)
	local tomorrow = os.date("*t", os.time() + 86400)
	---@cast tomorrow -string
	local rows = {{year = 2025, month = 3, day = 21, count = 3}}
	local repo = {
		getUserActivityDays = function(_, id, tz, start_date, end_date)
			t:eq(id, 42)
			t:eq(tz, timezone)
			t:eq(start_date.year, tomorrow.year - 1)
			t:eq(end_date.year, tomorrow.year)
			for _, date in ipairs({start_date, end_date}) do
				t:eq(date.month, tomorrow.month)
				t:eq(date.day, tomorrow.day)
			end
			return rows
		end,
	}
	---@cast repo sea.ActivityRepo
	local graph = UserActivityGraph(repo)
	t:eq(graph:getYearActivity(42, timezone), rows)
end

return test
