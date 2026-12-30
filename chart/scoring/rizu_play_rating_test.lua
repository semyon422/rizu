local rate = require("chart.scoring.rizu_play_rating").rate

local test = {}

---@param t testing.T
function test.accuracy_curve(t)
	t:aeq(rate(0.94, 30), 30 + 4 * math.log(4.1 / 6.1), 1e-10)
	t:eq(rate(0.96, 30), 30)
	t:aeq(rate(0.97, 30), 30 + 4 * math.log(4.1 / 3.1), 1e-10)
	t:eq(rate(0.98, 30), 32)
	t:eq(rate(0.9999, 24), 26)
	t:eq(rate(1, 24), 26)
end

---@param t testing.T
function test.bounds(t)
	t:eq(rate(1, nil), 0)
	t:eq(rate(1, 0), 0)
	t:eq(rate(0, 30), 0)
	t:eq(rate(0.5, 2), 0)
	local previous = 0
	for i = 1, 1000 do
		local rating = rate(i / 1000, 30)
		t:assert(rating >= previous and rating <= 32)
		previous = rating
	end
end

return test
