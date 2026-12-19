local PlayfieldRenderer = require("rizu.gameplay.views.PlayfieldRenderer")
local Animations = require("rizu.skin.hud.Animations")

---@alias rizu.gameplay.views.OsuHudRenderer.Rules {score: number, accuracy: number, combo: integer, combo_time: number?, previous_combo: integer?}

---@class rizu.gameplay.views.OsuHudRenderer : rizu.gameplay.views.PlayfieldRenderer
---@operator call: rizu.gameplay.views.OsuHudRenderer
---@field score_state rizu.skin.hud.Animations.NumberState
---@field accuracy_state rizu.skin.hud.Animations.NumberState
---@field hud_rules rizu.gameplay.views.OsuHudRenderer.Rules?
---@field hp_bar rizu.skin.hud.elements.OsuHpBar?
---@field progress rizu.skin.hud.elements.OsuRadialProgress?
local OsuHudRenderer = PlayfieldRenderer + {}

---@param game rizu.game.GameController
function OsuHudRenderer:new(game)
	PlayfieldRenderer.new(self, game)
	self.score_state, self.accuracy_state = {}, {}
end

---@param dt number
function OsuHudRenderer:updateHud(dt)
	local re = self.game.rhythm_engine
	---@cast re rizu.RulesEngine?
	if not re or not re.rules then return end
	local rules = re.rules --[[@as rizu.gameplay.views.OsuHudRenderer.Rules]]
	if self.hud_rules ~= rules then
		self.hud_rules = rules
		self.score_state.value, self.accuracy_state.value = nil, nil
		if self.hp_bar then
			self.hp_bar.display, self.hp_bar.initial, self.hp_bar.time = 1, false, 0
		end
	end
	Animations.number.osu.update(self.score_state, dt, rules.score, 0.75, 0.5)
	local percent = math.floor(rules.accuracy * 10000 + 0.5) / 100
	Animations.number.osu.update(self.accuracy_state, dt, percent, 0.5, 0.005)
	if self.hp_bar then self.hp_bar:update(dt, self.api) end
	if self.progress then self.progress:update(dt, self.api) end
end

---@param rules rizu.gameplay.views.OsuHudRenderer.Rules
---@param right number
---@param top number
---@param font rizu.skin.BitmapFont?
function OsuHudRenderer:drawScore(rules, right, top, font)
	local score = ("%08d"):format(math.floor((self.score_state.value or rules.score) + 0.5))
	local accuracy = ("%05.2f%%"):format(self.accuracy_state.value or rules.accuracy * 100)
	if font and font:getImage("5") and font:getImage("dot") and font:getImage("percent") then
		local height = font:draw(score, 0.6, top, right)
		local y = top + height + 3
		font:draw(accuracy, 0.36, y, right)
		local pie = self.progress
		if pie then
			-- Stable reserves two integer digits even when accuracy reaches 100%.
			local w, h = font:measure("00.00%")
			love.graphics.push("all")
			love.graphics.translate(right - w * 0.36 - 24 - pie.width / 2, y + h * 0.18 - pie.height / 2)
			pie:draw()
			love.graphics.pop()
		end
		return
	end

	love.graphics.setColor(1, 1, 1)
	local text_font = love.graphics.getFont()
	love.graphics.print(score, right - text_font:getWidth(score) * 1.5, top, 0, 1.5, 1.5)
	love.graphics.print(accuracy, right - text_font:getWidth(accuracy), top + text_font:getHeight() * 1.5 + 3)
end

---@param rules rizu.gameplay.views.OsuHudRenderer.Rules
---@param time number
---@param x number
---@param bottom number
---@param font rizu.skin.BitmapFont?
function OsuHudRenderer:drawCombo(rules, time, x, bottom, font)
	if not rules.combo_time then return end
	local age = math.max(0, time - rules.combo_time)
	local combo = rules.combo
	local alpha = 1
	if combo == 0 then
		alpha = math.max(0, 1 - age / 0.12)
		combo = math.ceil((rules.previous_combo or 0) * alpha)
	end
	if combo == 0 then return end

	local text = ("%dx"):format(combo)
	if font and (not font:getImage("5") or not font:getImage("x")) then font = nil end
	local pulse = rules.combo > 0 and math.max(0, 1 - age / 0.3) or 0
	if font then
		local width, height = font:measure(text)
		local origin = height * 0.625 + 9
		local bump = rules.combo > 0 and math.max(0, 1 - math.abs(age - 0.05) / 0.05) or 0
		local scale = 0.8 + 0.075 * bump ^ 2
		if pulse > 0 then
			local echo_scale = 0.8 + 0.45 * pulse
			font:draw(text, echo_scale, bottom - origin * echo_scale, x + (width - 3) * echo_scale, {1, 1, 1, 0.6 * pulse})
		end
		font:draw(text, scale, bottom - origin * scale, x + width * scale, {1, 1, 1, alpha})
	else
		local scale = (1 + pulse ^ 2 * 0.2) * 1.6
		love.graphics.setColor(1, 1, 1, alpha)
		love.graphics.print(text, x, bottom - love.graphics.getFont():getHeight() * scale, 0, scale, scale)
	end
end

return OsuHudRenderer
