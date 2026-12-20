local OsuHudRenderer = require("rizu.gameplay.views.OsuHudRenderer")
local CircleRenderer = require("rizu.gamemodes.osu.render.CircleRenderer")
local SliderRenderer = require("rizu.gamemodes.osu.render.SliderRenderer")
local SliderOverlayRenderer = require("rizu.gamemodes.osu.render.SliderOverlayRenderer")
local SpinnerRenderer = require("rizu.gamemodes.osu.render.SpinnerRenderer")
local SliderGraphics = require("rizu.gamemodes.osu.render.SliderGraphics")
local OsuSpriteRenderer = require("rizu.gamemodes.osu.osu.OsuSpriteRenderer")

---@class rizu.gamemodes.osu.render.AimRenderer : rizu.gameplay.views.OsuHudRenderer
---@operator call: rizu.gamemodes.osu.render.AimRenderer
local AimRenderer = OsuHudRenderer + {}

local judgement_colors = {
	[0] = {1, 0.42, 0.48},
	[50] = {1, 0.76, 0.4},
	[100] = {0.64, 0.91, 0.51},
	[300] = {0.56, 0.88, 1},
}

---@param game rizu.game.GameController
function AimRenderer:new(game)
	OsuHudRenderer.new(self, game)
	self.slider_graphics = SliderGraphics()
	self.prepared_rules = nil
end

function AimRenderer:load()
	local rules = self.game.rhythm_engine and self.game.rhythm_engine.rules
	if not rules or self.prepared_rules == rules then return end
	self.slider_graphics:prepare(rules)
	self.prepared_rules = rules
end

function AimRenderer:unload()
	self.slider_graphics:unload()
	self.prepared_rules = nil
end

---@param width number
---@param height number
---@return number scale
---@return number x
---@return number y
function AimRenderer:getField(width, height)
	local scale = math.max(0.001, math.min(width / 640, height / 480))
	return scale, (width - 512 * scale) / 2, (height - 384 * scale) / 2
end

---@param x number Window x coordinate in drawable pixels
---@param y number Window y coordinate in drawable pixels
---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform Maps viewport coordinates to drawable pixels
---@return number
---@return number
function AimRenderer:toChart(x, y, width, height, transform)
	x, y = transform:inverseTransformPoint(x, y)
	local scale, ox, oy = self:getField(width, height)
	return (x - ox) / scale, (y - oy) / scale
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform Maps viewport coordinates to drawable pixels
function AimRenderer:draw(width, height, transform)
	local re = self.game.rhythm_engine
	local rules = re and re.rules
	if not rules then return end
	self:load()
	local scale, ox, oy = self:getField(width, height)
	local time = re.visual_info.time
	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.setColor(0.04, 0.05, 0.08, 0.95)
	love.graphics.rectangle("fill", 0, 0, width, height)
	love.graphics.translate(ox, oy)
	love.graphics.scale(scale)
	love.graphics.setLineWidth(2)
	self:drawJudgements(rules, time)
	local objects = rules.objects
	local last_visible = 0
	for i, object in ipairs(objects) do
		if object.time - time > rules.preempt then break end
		last_visible = i
	end
	-- Earlier heads must remain on top of later members of a stack.
	for i = last_visible, 1, -1 do
		local object = objects[i]
		local spinner = rules.spinners[i]
		if spinner and not rules.states[i] then
			SpinnerRenderer.draw(spinner, time)
		end
		local slider = rules.sliders[i]
		if slider and not rules.states[i] then
			local alpha = SliderRenderer.drawBody(object, slider, time, rules.preempt, self.slider_graphics, i)
			if not rules.heads[i] then
				SliderOverlayRenderer.drawHead(object, rules.radius, time, rules.preempt)
			end
			SliderOverlayRenderer.drawBodyOverlays(slider, rules.radius, time, alpha,
				SliderRenderer.getSnakeEnd(object, time, rules.preempt))
		elseif not spinner and not rules.heads[i] then
			CircleRenderer.draw(object, rules.radius, time, rules.preempt)
		end
	end
	self:drawHealth(rules, 8 - ox / scale, 8 - oy / scale)
	self:drawScore(rules, (width - ox) / scale - 8, 4 - oy / scale)
	self:drawCombo(rules, time, 8 - ox / scale, (height - oy) / scale - 8)
	love.graphics.setColor(1, 0.85, 0.2)
	love.graphics.circle("line", rules.x, rules.y, 9)
	love.graphics.circle("fill", rules.x, rules.y, 3)
	love.graphics.pop()
end

---@param rules rizu.gamemodes.osu.CircleRules
---@param x number
---@param y number
function AimRenderer:drawHealth(rules, x, y)
	local fraction = self.hp_bar and self.hp_bar.display or rules.health.hp / 200
	love.graphics.setColor(0, 0, 0, 0.75)
	love.graphics.rectangle("fill", x, y, 204, 10)
	if fraction < 0.25 then
		love.graphics.setColor(1, 0.25, 0.3)
	else
		love.graphics.setColor(0.35, 1, 0.7)
	end
	love.graphics.rectangle("fill", x + 2, y + 2, 200 * fraction, 6)
	love.graphics.setColor(1, 1, 1)
end

---@param rules rizu.gamemodes.osu.CircleRules
---@param time number
---@param sprites rizu.gamemodes.osu.osu.OsuAimSprites?
function AimRenderer:drawJudgements(rules, time, sprites)
	for i = #rules.events, 1, -1 do
		local event = rules.events[i]
		local age = time - event.time
		if age >= 0.5 then break end
		if age >= 0 then
			local object = rules.objects[event.index]
			local x, y = object.x, object.y
			local slider = rules.sliders[event.index]
			if slider then x, y = slider.path:position(slider.timing:progress(slider.timing.end_time)) end
			y = y + rules.radius + 10
			local alpha = math.min(1, (0.5 - age) / 0.2)
			local frames = sprites and sprites.judgements[event.value]
			if sprites and frames and #frames > 0 then
				local framerate = sprites.animation_framerate or #frames / 0.5
				local frame = frames[math.min(#frames, math.floor(age * framerate) + 1)]
				OsuSpriteRenderer.draw(frame, x, y, OsuSpriteRenderer.getWidth(frame) * 0.75, alpha)
			else
				local color = judgement_colors[event.value]
				love.graphics.setColor(color[1], color[2], color[3], alpha)
				love.graphics.printf(event.hit and tostring(event.value) or "MISS",
					x - 40, y - love.graphics.getFont():getHeight() / 2, 80, "center")
			end
		end
	end
end

return AimRenderer
