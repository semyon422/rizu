local View = require("gui.View")
local FlowContainer = require("gui.layout.FlowContainer")
local TrackContainer = require("gui.layout.TrackContainer")
local Painter = require("gui.Painter")
local Colors = require("ui.Colors")
local Resources = require("ui.Resources")
local Sounds = require("ui.Sounds")
local Label = require("ui.views.Label")
local AvatarShader = require("ui.views.AvatarShader")
local ScrollView = require("gui.ScrollView")
local ChartCarousel = require("ui.screens.song_select_v2.ChartCarousel")

local lg = love.graphics

local MARGIN_X = 88
local PADDING_Y = 40
local HEADER_HEIGHT = 100
local AVATAR_SIZE = 96
local AVATAR_RADIUS = 14
local RADAR_SIZE = 400
local SIDEBAR_WIDTH = 340
local BODY_GAP = 48
local SOURCE_BUTTON_HEIGHT = 44
local LIST_BUTTON_HEIGHT = 42
-- Same scale as the web profile radar (sea/access/http/UserPage:getSkillsets): accuracy is already
-- 0..1, the skillsets are ratings out of 45.
local SKILL_MAX = 45

local ACCENT_COLOR = {0x96 / 255, 0xDC / 255, 0x2E / 255, 1}
local ACCURACY_COLOR = {0xF5 / 255, 0xC8 / 255, 0x42 / 255, 1}
local SPEED_COLOR = Colors.grade_x
local STAMINA_COLOR = Colors.danger
local JACKS_COLOR = ACCURACY_COLOR
local TECHNICAL_COLOR = Colors.grade_b
local DIVIDER_COLOR = {1, 1, 1, 0.18}
local VERTICAL_DIVIDER_COLOR = {0xF2 / 255, 0xF2 / 255, 1, 0.25}
local DIM_COLOR = {Colors.background[1], Colors.background[2], Colors.background[3], 0.55}

-- Forward declared: the radar reads the fractions of the class defined below.
local LocalProfile

---@class ui.screens.main_menu_v2.LocalProfile.Skill
---@field id string
---@field key string
---@field color gui.Color
local SKILLS = {
	{id = "speed", key = "main_menu.profile_speed", color = SPEED_COLOR},
	{id = "stamina", key = "main_menu.profile_stamina", color = STAMINA_COLOR},
	{id = "jacks", key = "main_menu.profile_jacks", color = JACKS_COLOR},
	{id = "technical", key = "main_menu.profile_technical", color = TECHNICAL_COLOR},
}

---@param value number?
---@return number
local function clamp01(value)
	return math.max(0, math.min(1, value or 0))
end

---@param count number?
---@return string
local function formatCount(count)
	local digits = tostring(math.floor(math.max(0, count or 0)))
	local grouped = ""
	while #digits > 3 do
		grouped = "," .. digits:sub(-3) .. grouped
		digits = digits:sub(1, -4)
	end
	return digits .. grouped
end

---One button of the sidebar lists: lime when selected, plain when not. Long names (online
---leaderboards) shrink to an ellipsis at their laid-out width.
---@class ui.screens.main_menu_v2.LocalProfile.ListButton : gui.View
---@operator call: ui.screens.main_menu_v2.LocalProfile.ListButton
---@field text string
---@field shown_text string
---@field value string Mode, "local"/"online", or a leaderboard id as a string
---@field centered boolean
---@field on_click fun(value: string)
---@field font love.Font
---@field selected boolean
local ListButton = View + {}

---@param text string
---@param value string
---@param centered boolean
---@param on_click fun(value: string)
function ListButton:new(text, value, centered, on_click)
	View.new(self)
	self.text = text
	self.shown_text = text
	self.value = value
	self.centered = centered
	self.on_click = on_click
	self.font = Resources.getFont("bold", 16)
	self.selected = false
	self.handles_mouse_input = true
	self:setPivot(0.5, 0.5)
	self:setSize(math.max(46, self.font:getWidth(text) + 26), 36)
end

function ListButton:onLayoutChanged()
	self.shown_text = ChartCarousel.fitText(self.font, self.text, math.max(0, self.width - 28))
end

---@param selected boolean
function ListButton:setSelected(selected)
	self.selected = selected
end

---@param e gui.HoverEvent
function ListButton:onHover(e)
	Sounds.play("hover")
end

---@param e gui.MouseDownEvent
function ListButton:onMouseDown(e)
	if e.button ~= 1 then return end
	self:scaleTo(0.94, 0.94, 0.08, "OutQuad")
	return true
end

---@param e gui.MouseUpEvent
function ListButton:onMouseUp(e)
	if e.button ~= 1 then return end
	self:scaleTo(1, 1, 0.12, "OutCubic")
	return true
end

---@param e gui.MouseClickEvent
function ListButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self:scaleTo(1, 1, 0.12, "OutCubic")
	Sounds.play("click")
	self.on_click(self.value)
	return true
end

function ListButton:draw()
	Painter.snapToPixel()
	if self.selected then
		Painter.setColorTable(ACCENT_COLOR)
		lg.rectangle("fill", 0, 0, self.width, self.height, 9)
	elseif self.mouse_over then
		Painter.setColorTable({1, 1, 1, 0.10})
		lg.rectangle("fill", 0, 0, self.width, self.height, 9)
	end
	Painter.setColorTable(self.selected and Colors.background or Colors.text)
	lg.setFont(self.font)
	local y = math.floor((self.height - self.font:getHeight()) / 2)
	if self.centered then
		lg.printf(self.shown_text, 0, y, self.width, "center")
	else
		lg.print(self.shown_text, 14, y)
	end
end

---@alias ui.screens.main_menu_v2.LocalProfile.Source "local"|"online"

---The numbers shown, from either source. All fields are nil for "nothing to show" (the player has
---no entry on the picked online leaderboard), which displays as dashes.
---@class ui.screens.main_menu_v2.LocalProfile.Data
---@field rating number?
---@field accuracy number? Normalized, 0..1
---@field play_time number? Seconds
---@field play_count integer?
---@field skills sea.access.UserProfile.Skills?
---@field rank integer? Online only

---The pentagon radar: accuracy on top, then the four skillsets clockwise.
---@class ui.screens.main_menu_v2.LocalProfile.Radar : gui.View
---@operator call: ui.screens.main_menu_v2.LocalProfile.Radar
---@field labels string[]
---@field fractions number[] Five values in axis order
local Radar = View + {}

---@param localization ui.localization.Localization
function Radar:new(localization)
	View.new(self)
	self.labels = {
		localization:get("main_menu.profile_accuracy"),
		localization:get("main_menu.profile_speed"),
		localization:get("main_menu.profile_stamina"),
		localization:get("main_menu.profile_jacks"),
		localization:get("main_menu.profile_technical"),
	}
	self.fractions = {0, 0, 0, 0, 0}
	self:setSize(RADAR_SIZE, RADAR_SIZE)
end

---@param data ui.screens.main_menu_v2.LocalProfile.Data
function Radar:setData(data)
	self.fractions = LocalProfile.radarFractions(data)
end

function Radar:draw()
	Painter.snapToPixel()
	local cx, cy = self.width / 2, self.height / 2
	local radius = math.min(self.width, self.height) / 2 - 54

	---@type number[]
	local cosines = {}
	---@type number[]
	local sines = {}
	---@type number[][]
	local outer = {}
	---@type number[][]
	local mid = {}
	for i = 1, 5 do
		local angle = math.rad(-90 + (i - 1) * 72)
		local cos, sin = math.cos(angle), math.sin(angle)
		cosines[i], sines[i] = cos, sin
		outer[i] = {cx + cos * radius, cy + sin * radius}
		mid[i] = {cx + cos * radius * 0.5, cy + sin * radius * 0.5}
	end

	---@param points number[][]
	---@return number[]
	local function polygon(points)
		---@type number[]
		local flat = {}
		for _, point in ipairs(points) do
			flat[#flat + 1] = point[1]
			flat[#flat + 1] = point[2]
		end
		return flat
	end
	---@param points number[][]
	---@param color gui.Color
	local function ring(points, color)
		Painter.setColorTable(color)
		local flat = polygon(points)
		flat[#flat + 1] = flat[1]
		flat[#flat + 1] = flat[2]
		lg.line(flat)
	end

	ring(mid, {1, 1, 1, 0.12})
	ring(outer, {1, 1, 1, 0.28})
	Painter.setColorTable({1, 1, 1, 0.18})
	for i = 1, 5 do
		lg.line(cx, cy, outer[i][1], outer[i][2])
	end

	---@type number[][]
	local values = {}
	for i = 1, 5 do
		values[i] = {
			cx + cosines[i] * radius * self.fractions[i],
			cy + sines[i] * radius * self.fractions[i],
		}
	end
	Painter.setColorTable({ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 0.28})
	lg.polygon("fill", polygon(values))
	ring(values, {ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 0.95})

	Painter.setColorTable(Colors.accent)
	for _, point in ipairs(values) do
		lg.circle("fill", point[1], point[2], 5, 16)
	end

	local font = Resources.getFont("bold", 16)
	Painter.setColorTable(Colors.text)
	lg.setFont(font)
	for i, label in ipairs(self.labels) do
		local text_width = font:getWidth(label)
		local lx = cx + cosines[i] * radius * 1.22
		local ly = cy + sines[i] * radius * 1.22
		local x = lx
		if cosines[i] > 0.35 then
			x = lx + 6
		elseif cosines[i] < -0.35 then
			x = lx - text_width - 6
		else
			x = lx - text_width / 2
		end
		lg.print(label, math.floor(x), math.floor(ly - font:getHeight() / 2))
	end
end

---The profile over the main menu background: online avatar and name, the stats of the picked
---keymode (local) or leaderboard (online), a sidebar list to pick between them, a radar and the
---four skillset values. Clicking the header (or cancelling, handled by the main menu) goes back.
---@class ui.screens.main_menu_v2.LocalProfile : gui.layout.TrackContainer
---@operator call: ui.screens.main_menu_v2.LocalProfile
---@field ui ui.UserInterface
---@field on_back fun()
---@field source ui.screens.main_menu_v2.LocalProfile.Source
---@field mode string Current local inputmode, e.g. "4key"
---@field leaderboard_id integer?
---@field boards rizu.api.Online.Leaderboard[]
---@field data ui.screens.main_menu_v2.LocalProfile.Data
---@field source_buttons ui.screens.main_menu_v2.LocalProfile.ListButton[]
---@field list_buttons ui.screens.main_menu_v2.LocalProfile.ListButton[]
---@field list_title ui.views.Label
---@field list_content gui.layout.FlowContainer
---@field subtitle_row gui.layout.FlowContainer
---@field subtitle_prefix ui.views.Label
---@field subtitle_suffix ui.views.Label
---@field name_label ui.views.Label
---@field name_column gui.layout.FlowContainer
---@field rating_label ui.views.Label
---@field rating_value ui.views.Label
---@field accuracy_value ui.views.Label
---@field time_value ui.views.Label
---@field count_value ui.views.Label
---@field stat_columns gui.layout.FlowContainer[]
---@field skill_values {[string]: ui.views.Label}
---@field skill_columns gui.layout.FlowContainer[]
---@field skills_row gui.layout.FlowContainer
---@field lower_group gui.layout.FlowContainer Radar and skills, centered as one group
---@field stats_row gui.layout.FlowContainer
---@field radar ui.screens.main_menu_v2.LocalProfile.Radar
---@field avatar_shader love.Shader?
---@field unsubscribes fun()[]
LocalProfile = TrackContainer + {}

---@param inputmode string e.g. "7key1scratch"
---@return string e.g. "7K1S"
function LocalProfile.formatMode(inputmode)
	return (inputmode:gsub("key", "K"):gsub("scratch", "S"):upper())
end

---@param count number?
---@return string
function LocalProfile.formatCount(count)
	return formatCount(count)
end

---@param seconds number
---@return string
function LocalProfile.formatPlayTime(seconds)
	seconds = math.max(0, seconds or 0)
	if seconds < 3600 then
		return ("%dm"):format(math.floor(seconds / 60 + 0.5))
	end
	return ("%.1fh"):format(seconds / 3600)
end

---Radar axis fractions in Radar order: accuracy, speed, stamina, jacks, technical.
---@param data ui.screens.main_menu_v2.LocalProfile.Data
---@return number[]
function LocalProfile.radarFractions(data)
	local skills = data.skills
	return {
		clamp01(data.accuracy),
		clamp01((skills and skills.speed or 0) / SKILL_MAX),
		clamp01((skills and skills.stamina or 0) / SKILL_MAX),
		clamp01((skills and skills.jacks or 0) / SKILL_MAX),
		clamp01((skills and skills.technical or 0) / SKILL_MAX),
	}
end

---@param ui ui.UserInterface
---@param on_back fun()
function LocalProfile:new(ui, on_back)
	TrackContainer.new(self, {
		direction = "column",
		gap = 24,
		padding = {MARGIN_X, PADDING_Y, MARGIN_X, PADDING_Y},
	})
	self.ui = ui
	self.on_back = on_back
	self.handles_mouse_input = true
	self.source = "local"
	self.boards = {}
	self.source_buttons = {}
	self.list_buttons = {}
	self.stat_columns = {}
	self.skill_values = {}
	self.skill_columns = {}
	local localization = ui.localization
	self.mode = ui.api.scores:getLocalProfileModes()[1] or "4key"

	self:createHeader(localization)
	local divider = View()
	divider:setDraw(function(view)
		Painter.setColorTable(DIVIDER_COLOR)
		lg.rectangle("fill", 0, 0, view.width, 1)
	end)
	self:add(divider, 1)
	self:createBody(localization)

	self.data = {
		rating = 0, accuracy = 0, play_time = 0, play_count = 0,
		skills = {speed = 0, stamina = 0, jacks = 0, technical = 0},
	}
	self:applyProfile(self.data)
end

---@private
---@param localization ui.localization.Localization
function LocalProfile:createHeader(localization)
	local header = View()
	self:add(header, HEADER_HEIGHT)

	local avatar = header:add(View():setSize(AVATAR_SIZE, AVATAR_SIZE))
	avatar:setAlignment(0, 0.5)
	avatar:setDraw(function() self:drawAvatar() end)

	local column = header:add(FlowContainer({direction = "column", gap = 4, align = 0}))
	self.name_column = column
	self.name_label = column:add(Label({font_name = "bold", font_size = 44}))
	self:updateName()
	local subtitle = column:add(FlowContainer({direction = "row", gap = 8, align = 0.5}))
	self.subtitle_row = subtitle
	self.subtitle_prefix = subtitle:add(Label({font_name = "bold", font_size = 18, color = ACCENT_COLOR}))
	self.subtitle_suffix = subtitle:add(Label({
		font_name = "medium", font_size = 18, color = Colors.text,
	}))
	subtitle:fitContent()
	column:fitContent()
	column:setAlignment(0, 0.5):addPosition(AVATAR_SIZE + 24, 0)

	local stats = header:add(FlowContainer({direction = "row", gap = 24, align = 0.5}))
	self.stats_row = stats
	local first = true
	---@param label ui.views.Label
	---@param color gui.Color
	---@return ui.views.Label
	local function add_stat(label, color)
		if not first then
			local divider = stats:add(View():setSize(9, 52))
			divider:setDraw(function(view)
				Painter.setColorTable(VERTICAL_DIVIDER_COLOR)
				Resources.sprites.pixel:draw(math.floor(view.width / 2), 0, 0, 1, view.height)
			end)
		end
		first = false
		local stat_column = stats:add(FlowContainer({direction = "column", gap = 4, align = 0}))
		self.stat_columns[#self.stat_columns + 1] = stat_column
		stat_column:add(label)
		local value = stat_column:add(Label({font_name = "bold", font_size = 40, text = "-", color = color}))
		stat_column:fitContent()
		return value
	end
	self.rating_label = Label({font_name = "medium", font_size = 13, color = Colors.muted})
	self.rating_value = add_stat(self.rating_label, ACCENT_COLOR)
	self.accuracy_value = add_stat(Label({
		font_name = "medium", font_size = 13, text = localization:get("main_menu.profile_accuracy"):upper(),
		color = Colors.muted,
	}), ACCURACY_COLOR)
	self.time_value = add_stat(Label({
		font_name = "medium", font_size = 13, text = localization:get("main_menu.profile_play_time"):upper(),
		color = Colors.muted,
	}), Colors.text)
	self.count_value = add_stat(Label({
		font_name = "medium", font_size = 13, text = localization:get("main_menu.profile_play_count"):upper(),
		color = Colors.muted,
	}), Colors.text)
	stats:fitContent()
	stats:setAlignment(1, 0.5)
end

---@private
---@param localization ui.localization.Localization
function LocalProfile:createBody(localization)
	local body = TrackContainer({direction = "row", gap = BODY_GAP})
	self:add(body, "*")
	local sidebar = body:add(View(), SIDEBAR_WIDTH)
	self:createSidebar(sidebar, localization)
	local main = body:add(View(), "*")
	self:createLower(main, localization)
end

---@private
---@param sidebar gui.View
---@param localization ui.localization.Localization
function LocalProfile:createSidebar(sidebar, localization)
	local sources = sidebar:add(FlowContainer({direction = "row", gap = 8, align = 0.5}))
	for _, source in ipairs({"local", "online"}) do
		local key = source == "local" and "main_menu.profile_local" or "main_menu.profile_online"
		local button = sources:add(ListButton(localization:get(key):upper(), source, true, function(picked)
			self:setSource(picked --[[@as ui.screens.main_menu_v2.LocalProfile.Source]])
		end))
		button:setSize((SIDEBAR_WIDTH - 8) / 2, SOURCE_BUTTON_HEIGHT)
		self.source_buttons[#self.source_buttons + 1] = button
	end
	sources:fitContent()
	sources:setAlignment(0.5, 0)

	self.list_title = sidebar:add(Label({font_name = "bold", font_size = 15, color = Colors.muted}))
	self.list_title:setAlignment(0, 0):addPosition(2, SOURCE_BUTTON_HEIGHT + 16)

	self.list_content = FlowContainer({direction = "column", gap = 6})
	sidebar:add(ScrollView(self.list_content)):anchorFill(0, SOURCE_BUTTON_HEIGHT + 44, 0, 0)
	self:rebuildList()
end

---Rebuilds the sidebar list for the current source: keymodes when local, leaderboards when online.
---@private
function LocalProfile:rebuildList()
	local localization = self.ui.localization
	self.list_content:clear()
	self.list_buttons = {}

	---@param text string
	---@param value string
	---@param on_click fun(value: string)
	local function add_button(text, value, on_click)
		local button = self.list_content:add(ListButton(text, value, false, on_click))
		button:setSize(SIDEBAR_WIDTH, LIST_BUTTON_HEIGHT)
		self.list_buttons[#self.list_buttons + 1] = button
	end

	if self.source == "local" then
		self.list_title:setText(localization:get("main_menu.profile_key_mode"):upper())
		for _, mode in ipairs(self.ui.api.scores:getLocalProfileModes()) do
			add_button(LocalProfile.formatMode(mode), mode, function(picked) self:setMode(picked) end)
		end
	else
		self.list_title:setText(localization:get("main_menu.profile_leaderboard"):upper())
		self.boards = self.ui.api.online:getLeaderboards()
		local kept = false
		for _, board in ipairs(self.boards) do
			if board.id == self.leaderboard_id then kept = true end
		end
		if not kept then
			self.leaderboard_id = self.boards[1] and self.boards[1].id or nil
		end
		for _, board in ipairs(self.boards) do
			add_button(board.name, tostring(board.id), function(picked)
				local id = tonumber(picked)
				if id then self:setLeaderboard(id) end
			end)
		end
	end
	self.list_content:fitContent()
	self:updateSelection()
end

---@private
---@return string
function LocalProfile:currentValue()
	if self.source == "local" then return self.mode end
	return self.leaderboard_id and tostring(self.leaderboard_id) or ""
end

---@private
function LocalProfile:updateSelection()
	for _, button in ipairs(self.source_buttons) do
		button:setSelected(button.value == self.source)
	end
	local value = self:currentValue()
	for _, button in ipairs(self.list_buttons) do
		button:setSelected(button.value == value)
	end
end

---@private
---@param main gui.View
---@param localization ui.localization.Localization
function LocalProfile:createLower(main, localization)
	-- Radar and skill values form one group, centered in the area right of the sidebar and on each other's Y.
	local group = main:add(FlowContainer({direction = "row", gap = 64, align = 0.5}))
	self.lower_group = group
	self.radar = group:add(Radar(localization))

	local skills = group:add(FlowContainer({direction = "row", gap = 72, align = 0.5}))
	self.skills_row = skills
	for _, skill in ipairs(SKILLS) do
		local column = skills:add(FlowContainer({direction = "column", gap = 10, align = 0}))
		self.skill_columns[#self.skill_columns + 1] = column
		local color = skill.color
		local tick = column:add(View():setSize(28, 4))
		tick:setDraw(function(view)
			Painter.setColorTable(color)
			lg.rectangle("fill", 0, 0, view.width, view.height)
		end)
		column:add(Label({
			font_name = "bold", font_size = 15, text = localization:get(skill.key):upper(),
		}))
		self.skill_values[skill.id] = column:add(Label({
			font_name = "bold", font_size = 48, text = "-", color = color,
		}))
		column:fitContent()
	end
	skills:fitContent()
	group:fitContent()
	group:setAlignment(0.5, 0.5)
end

function LocalProfile:load()
	local online = self.ui.api.online
	self.unsubscribes = {
		online:on("account_changed", function()
			self:updateName()
			if self.source == "online" then
				self:rebuildList()
				self:refresh()
			end
		end),
		online:on("leaderboards_changed", function(err)
			if self.source ~= "online" then return end
			if err then
				self.ui.api.notifications:post("error", "local_profile_failed",
					self.ui.localization:get("main_menu.profile_load_failed"), err)
			end
			self:rebuildList()
			self:refresh()
		end),
	}
	self:updateName()
end

function LocalProfile:unload()
	for _, unsubscribe in ipairs(self.unsubscribes or {}) do unsubscribe() end
	self.unsubscribes = {}
end

function LocalProfile:updateName()
	local online = self.ui.api.online
	self.name_label:setText(online:getUsername() or self.ui.localization:get("song_select.username"))
	self.name_column:fitContent()
end

---@private
function LocalProfile:updateSourceLabels()
	local localization = self.ui.localization
	if self.source == "local" then
		local mode = LocalProfile.formatMode(self.mode)
		self.subtitle_prefix.color = ACCENT_COLOR
		self.subtitle_prefix:setText(mode)
		self.subtitle_suffix:setText("• " .. localization:get("main_menu.profile_local"))
		self.rating_label:setText(localization:get("main_menu.profile_rating", {mode = mode}):upper())
	else
		self.subtitle_prefix.color = ACCURACY_COLOR
		if self.data.rank then
			self.subtitle_prefix:setText(localization:get("main_menu.profile_rank", {rank = self.data.rank}))
		else
			self.subtitle_prefix:setText(localization:get("main_menu.profile_online"))
		end
		self.subtitle_suffix:setText("• " .. localization:get("main_menu.profile_global"))
		self.rating_label:setText(localization:get("main_menu.profile_rating_plain"):upper())
	end
	self.subtitle_row:fitContent()
	for _, column in ipairs(self.stat_columns) do column:fitContent() end
	self.stats_row:fitContent()
	self.name_column:fitContent()
end

---@param source ui.screens.main_menu_v2.LocalProfile.Source
function LocalProfile:setSource(source)
	if source == self.source then return end
	self.source = source
	self:rebuildList()
	-- Blank until the new source answers, so its labels never sit over the other source's numbers.
	self:applyProfile({})
	self:refresh()
end

---@param mode string
function LocalProfile:setMode(mode)
	if mode == self.mode then return end
	self.mode = mode
	self:updateSelection()
	self:updateSourceLabels()
	self:refresh()
end

---@param leaderboard_id integer
function LocalProfile:setLeaderboard(leaderboard_id)
	if leaderboard_id == self.leaderboard_id then return end
	self.leaderboard_id = leaderboard_id
	self:updateSelection()
	self:refresh()
end

---Asks for the numbers of the current source again, so plays made since are counted.
function LocalProfile:refresh()
	if self.source == "online" then
		self:refreshOnline()
	else
		self:refreshLocal()
	end
end

---@private
function LocalProfile:refreshLocal()
	local mode = self.mode
	self.ui.api.scores:getLocalProfile(mode, function(profile, err)
		-- A slower answer for a keymode picked earlier must not overwrite the current one.
		if self.source ~= "local" or self.mode ~= mode then return end
		if not profile then
			self.ui.api.notifications:post("error", "local_profile_failed",
				self.ui.localization:get("main_menu.profile_load_failed"), err)
			return
		end
		self:applyProfile({
			rating = profile.rating, accuracy = profile.accuracy, play_time = profile.play_time,
			play_count = profile.play_count, skills = profile.skills,
		})
	end)
end

---@private
function LocalProfile:refreshOnline()
	local leaderboard_id = self.leaderboard_id
	if not leaderboard_id then
		self:applyProfile({})
		return
	end
	local stats = self.ui.api.online:getLeaderboardStats(leaderboard_id)
	if self.source ~= "online" or self.leaderboard_id ~= leaderboard_id then return end
	if not stats then
		self:applyProfile({})
		return
	end
	self:applyProfile({
		rating = stats.rating, accuracy = stats.accuracy, play_time = stats.play_time,
		play_count = stats.play_count, skills = stats.skills, rank = stats.rank,
	})
end

---@private
---@param data ui.screens.main_menu_v2.LocalProfile.Data
function LocalProfile:applyProfile(data)
	self.data = data
	self:updateSourceLabels()
	self:updateSelection()
	self.rating_value:setText(data.rating and ("%.2f"):format(data.rating) or "-")
	self.accuracy_value:setText(data.accuracy and ("%.2f%%"):format(data.accuracy * 100) or "-")
	self.time_value:setText(data.play_time and LocalProfile.formatPlayTime(data.play_time) or "-")
	self.count_value:setText(data.play_count and formatCount(data.play_count) or "-")
	for _, skill in ipairs(SKILLS) do
		local value = data.skills and data.skills[skill.id]
		self.skill_values[skill.id]:setText(value and ("%.2f"):format(value) or "-")
	end
	self.radar:setData(data)
	for _, column in ipairs(self.stat_columns) do column:fitContent() end
	self.stats_row:fitContent()
	for _, column in ipairs(self.skill_columns) do column:fitContent() end
	self.skills_row:fitContent()
	self.lower_group:fitContent()
end

---@param e gui.MouseClickEvent
function LocalProfile:onMouseClick(e)
	if e.button ~= 1 then return end
	-- Only the header goes back; clicks elsewhere (the picker consumes its own) do nothing.
	local x, y = self.world_transform:inverseTransformPoint(e.x, e.y)
	if y >= PADDING_Y + HEADER_HEIGHT then return end
	if x > MARGIN_X + AVATAR_SIZE + 24 + self.name_column.width then return end
	self.on_back()
	return true
end

function LocalProfile:draw()
	-- Dim the background so the numbers stay readable over any of it. Children draw over this.
	Painter.setColorTable(DIM_COLOR)
	lg.rectangle("fill", 0, 0, self.width, self.height)
end

function LocalProfile:drawAvatar()
	local shader = self.avatar_shader or AvatarShader.new()
	self.avatar_shader = shader
	local online = self.ui.api.online
	Painter.setColorRgb(1, 1, 1)
	AvatarShader.draw(shader, online:getAvatar(online:getAvatarUrl()), 0, 0, AVATAR_SIZE, AVATAR_RADIUS)
end

return LocalProfile
