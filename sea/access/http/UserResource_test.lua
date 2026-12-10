local etlua = require("web.etlua")
local io_util = require("io_util")
local UserPage = require("sea.access.http.UserPage")
local Leaderboard = require("sea.leaderboards.Leaderboard")
local LeaderboardUser = require("sea.leaderboards.LeaderboardUser")

local test = {}

---@param t testing.T
function test.profile_imports_render_accuracy_without_legacy_modules(t)
	local source = assert(io_util.read_file("sea/access/http/user.etlua"))
	local imports = assert(source:match("^(.-)<div"))
	local render = assert(etlua.compile(imports .. [[Accuracy: <%= math.floor(erfunc.erf(0.032 / (0.016 * math.sqrt(2))) * 100 + 0.5) %>]]))
	---@param name string
	---@return any
	local function release_require(name)
		assert(not name:match("^libchart%."), "legacy chart modules are not shipped in server releases")
		return require(name)
	end
	local html, err = render({require = release_require})
	t:assert(html, err)
	t:ne(assert(html):find("Accuracy: 95", 1, true), nil)
end

---@param ratings {speed: number, stamina: number, jacks: number, technical: number}
---@return string?
---@return string?
local function render_profile(ratings)
	local lb = Leaderboard()
	lb.id = 1

	local lb_user = LeaderboardUser()
	lb_user.total_accuracy = 0.01

	---@type any[]
	local chartplayviews = {}
	for i = 1, 20 do
		chartplayviews[i] = {
			accuracy = 0.01,
			rating = 25,
			rating_pp = 0,
			rating_rizu = 0,
			rating_speed = ratings.speed,
			rating_stamina = ratings.stamina,
			rating_jacks = ratings.jacks,
			rating_technical = ratings.technical,
			chartmeta_level = 0,
			difftable_level = 0,
		}
	end

	local leaderboards = {
		getLeaderboard = function(_, _)
			return lb
		end,
		getLeaderboardUser = function(_, _)
			return lb_user
		end,
		getBestChartplaysFull = function(_, _)
			return chartplayviews
		end,
		getBestSkillsetChartplays = function(_, _)
			return chartplayviews
		end,
	}

	local target_user = {
		latest_activity = os.time(),
		play_time = 0,
		hasRole = function()
			return false
		end,
	}
	local users_access = {
		canUpdateSelf = function()
			return false
		end,
	}

	local page = UserPage(
		users_access --[[@as any]],
		nil --[[@as any]],
		target_user --[[@as any]],
		leaderboards --[[@as any]],
		nil --[[@as any]]
	)
	page:setActivity({}, {seconds = function()
		return 0
	end} --[[@as any]])

	local now = os.time()
	local env = {
		page = page,
		user = {
			id = 1,
			name = "Test",
			country_code = "xx",
			discord = "",
			banner = "",
			avatar = "",
			description = "",
			created_at = now,
			latest_activity = now,
			chartplays_count = 0,
			enable_gradient = false,
		},
		user_badges = {},
		leaderboards = {},
		leaderboard = {id = 1, name = "Main", rating_calc = "pp"},
		leaderboard_user = nil,
		leaderboard_user_history = nil,
		scores = {},
		dan_clears = {},
		query = {scores = "top"},
		edit_description = false,
		total_rating = {
			accuracy = 0.01,
			get = function()
				return 0
			end,
		},
	}

	local source = assert(io_util.read_file("sea/access/http/user.etlua"))
	local render = etlua.compile(source)
	local ok, result = pcall(render, env)

	if not ok then
		return nil, result
	end

	return result
end

---@param t testing.T
function test.profile_renders_skillsets_at_all_times(t)
	local html, err = render_profile({speed = 22.5, stamina = 36, jacks = 9, technical = 31.5})
	t:assert(html, err)
	t:ne(assert(html):find("user__skillsets", 1, true), nil)
	-- 22.5 on the 0-45 skillset scale fills half the bar.
	t:ne(assert(html):find("width:50.00%", 1, true), nil)
	t:ne(assert(html):find("22.50", 1, true), nil)
	-- The old general-stats row is gone.
	t:eq(assert(html):find('<nav class="level">', 1, true), nil)
	-- Right-side sections use separators instead of outlined boxes.
	t:eq(assert(html):find("border-box", 1, true), nil)

	local with_zero, with_zero_err = render_profile({speed = 0, stamina = 0, jacks = 0, technical = 0})
	t:assert(with_zero, with_zero_err)
	t:ne(assert(with_zero):find("user__skillsets", 1, true), nil)
	t:ne(assert(with_zero):find("width:0.00%", 1, true), nil)
end

return test
