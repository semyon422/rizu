local rizu_play_rating = require("chart.scoring.rizu_play_rating")

local test = {}

function test.multiplier_knots(t)
	for _, p in ipairs({{0.8, 0}, {0.88, 0.4}, {0.93, 0.8}, {0.96, 1},
		{0.98, 1.04}, {0.99, 1.065}, {0.995, 1.08}, {1, 1.1}}) do
		t:aeq(rizu_play_rating.multiplier(p[1]), p[2], 1e-9)
	end
end

function test.multiplier_interpolates_and_clamps(t)
	t:aeq(rizu_play_rating.multiplier(0.85), 0.25, 1e-9)
	t:aeq(rizu_play_rating.multiplier(0.92), 0.72, 1e-9)
	t:aeq(rizu_play_rating.multiplier(0.975), 1.03, 1e-9)
	t:eq(rizu_play_rating.multiplier(0.7), 0)
	t:eq(rizu_play_rating.multiplier(1.1), 1.1)
end

function test.rate_uses_rizu_difficulty(t)
	t:eq(rizu_play_rating.rate(1, 40), 44)
	t:eq(rizu_play_rating.rate(0.96, 40), 40)
	t:eq(rizu_play_rating.rate(0.8, 40), 0)
	t:eq(rizu_play_rating.rate(1, nil), 0, "unrated keymodes have no play rating")
end

return test
