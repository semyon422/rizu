local AimRenderer = require("rizu.gamemodes.osu.render.AimRenderer")
local CircleRules = require("rizu.gamemodes.osu.CircleRules")
local TestChart = require("rizu.gameplay.modes.TestChart")
local test = {}

---@param t testing.T
function test.pointer_mapping_round_trips_across_transformed_viewports(t)
	for _, size in ipairs({{640, 480}, {1280, 720}, {900, 1200}}) do
		local view = AimRenderer(nil)
		-- A non-axis-aligned affine transform, equivalent to a translated,
		-- rotated, scaled, and skewed love.Transform.
		local transform = {a = 1.117, b = 0.355, c = -0.195, d = 0.743, x = 15, y = 20}
		function transform:transformPoint(x, y)
			return self.a * x + self.c * y + self.x, self.b * x + self.d * y + self.y
		end
		function transform:inverseTransformPoint(x, y)
			local determinant = self.a * self.d - self.b * self.c
			x, y = x - self.x, y - self.y
			return (self.d * x - self.c * y) / determinant, (-self.b * x + self.a * y) / determinant
		end
		local scale, ox, oy = view:getField(size[1], size[2])
		local x, y = transform:transformPoint(ox + 123 * scale, oy + 321 * scale)
		x, y = view:toChart(x, y, size[1], size[2], transform)
		t:aeq(x, 123, 1e-9)
		t:aeq(y, 321, 1e-9)
	end
end

---@param t testing.T
function test.draws_recent_judgements_below_their_objects(t)
	local rules = CircleRules(TestChart.create({
		circle_size = 5, approach_rate = 5, overall_difficulty = 5,
		objects = {{time = 1, x = 100, y = 120, kind = "circle", sounds = {}}},
	}, "osu"))
	rules:judge(1, 0, 0)
	rules:judge(1, 0.9, 300)
	rules:judge(1, 1.1, 50)

	local rendered = {} ---@type (string|number)[][]
	---@param label string
	---@param x number
	---@param y number
	local function capture(label, x, y)
		rendered[#rendered + 1] = {label, x, y}
	end
	local previous_love = rawget(_G, "love")
	rawset(_G, "love", {graphics = {
		setColor = function() end,
		getFont = function() return {getHeight = function() return 12 end} end,
		printf = capture,
	}})
	local ok, err = pcall(AimRenderer.drawJudgements, AimRenderer, rules, 1)
	rawset(_G, "love", previous_love)
	assert(ok, err)
	t:tdeq(rendered, {{"300", 60, 156}})
end

return test
