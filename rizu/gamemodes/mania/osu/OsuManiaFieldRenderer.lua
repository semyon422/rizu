local class = require("class")
local TextureImage = require("rizu.skin.TextureImage")
local lg = love.graphics
local LINE_COLOR = {1, 1, 1, 1}

---@class rizu.gamemodes.mania.osu.OsuManiaFieldRenderer
---@operator call: rizu.gamemodes.mania.osu.OsuManiaFieldRenderer
local OsuManiaFieldRenderer = class()

function OsuManiaFieldRenderer:update(dt) end

---@param renderer rizu.gamemodes.mania.osu.OsuManiaRenderer
---@param field_left number
---@param field_width number
function OsuManiaFieldRenderer:drawBackground(renderer, field_left, field_width)
	lg.setColor(0.025, 0.03, 0.045, 0.94)
	TextureImage.rectangle(renderer.skin_graphics, field_left, 0, field_width, 480)
end

---@param renderer rizu.gamemodes.mania.osu.OsuManiaRenderer
---@param column integer
---@param lane_width number
---@param lane_x number
---@param alpha number?
function OsuManiaFieldRenderer:drawLane(renderer, column, lane_width, lane_x, alpha)
	local color = renderer:getColumnLineColor(column)
	lg.setColor(color[1], color[2], color[3], alpha or color[4])
	TextureImage.rectangle(renderer.skin_graphics, lane_x - lane_width / 2, 0, lane_width, 480)
end

---@param renderer rizu.gamemodes.mania.osu.OsuManiaRenderer
---@param lane_widths number[]
---@param lane_xs number[]
function OsuManiaFieldRenderer:drawLanes(renderer, lane_widths, lane_xs)
	for column = 1, renderer.columns do
		self:drawLane(renderer, column, lane_widths[column], lane_xs[column])
	end
end

---@param renderer rizu.gamemodes.mania.osu.OsuManiaRenderer
---@param field_left number
---@param field_width number
---@param lane_widths number[]
---@param lane_xs number[]
---@param hit_y number
---@param width_scale number
function OsuManiaFieldRenderer:drawGuides(renderer, field_left, field_width, lane_widths, lane_xs, hit_y, width_scale)
	local color = renderer:getSkinColor("ColourColumnLine", LINE_COLOR)
	for edge = 0, renderer.columns do
		local x = edge == 0 and field_left or lane_xs[edge] + lane_widths[edge] / 2
		local width = (renderer.column_lines[edge + 1] or 0) * width_scale
		if width > 0 then
			lg.setColor(color[1], color[2], color[3], color[4] * 0.7)
			TextureImage.rectangle(renderer.skin_graphics, x - width / 2, 0, width, 480)
		end
	end
	if renderer.judgement_line then
		color = renderer:getSkinColor("ColourJudgementLine", LINE_COLOR)
		lg.setColor(color[1], color[2], color[3], color[4] * 0.9)
		TextureImage.rectangle(renderer.skin_graphics, field_left, hit_y - 1, field_width, 2)
	end
end

---@param renderer rizu.gamemodes.mania.osu.OsuManiaRenderer
---@param field_left number
---@param field_width number
---@param lane_widths number[]
---@param lane_xs number[]
---@param hit_y number
---@param width_scale number
function OsuManiaFieldRenderer:draw(renderer, field_left, field_width, lane_widths, lane_xs, hit_y, width_scale)
	self:drawBackground(renderer, field_left, field_width)
	self:drawLanes(renderer, lane_widths, lane_xs)
	self:drawGuides(renderer, field_left, field_width, lane_widths, lane_xs, hit_y, width_scale)
end

return OsuManiaFieldRenderer
