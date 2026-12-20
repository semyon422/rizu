local BitmapFont = require("rizu.skin.BitmapFont")
local OsuHpBar = require("rizu.skin.hud.elements.OsuHpBar")
local OsuRadialProgress = require("rizu.skin.hud.elements.OsuRadialProgress")
local SkinTextures = require("rizu.skin.SkinTextures")
local FruitsRenderer = require("rizu.gamemodes.catch.render.FruitsRenderer")
local OsuFruitsGraphics = require("rizu.gamemodes.catch.osu.OsuFruitsGraphics")
local TextureImage = require("rizu.skin.TextureImage")

local fruits = {"pear", "grapes", "apple", "orange"}

---@class rizu.gamemodes.catch.osu.OsuFruitsRenderer : rizu.gamemodes.catch.render.FruitsRenderer
---@operator call: rizu.gamemodes.catch.osu.OsuFruitsRenderer
---@field skin rizu.skin.Skin?
---@field hp_bar rizu.skin.hud.elements.OsuHpBar
---@field progress rizu.skin.hud.elements.OsuRadialProgress
---@field skin_graphics rizu.gamemodes.catch.osu.OsuFruitsGraphics
---@field hyperdash_color number[]
---@field hyperdash_fruit_color number[]
local OsuFruitsRenderer = FruitsRenderer + {}

---@param game rizu.game.GameController
---@param skin rizu.skin.Skin?
function OsuFruitsRenderer:new(game, skin)
	FruitsRenderer.new(self, game)
	self.skin = skin
	self.skin_graphics = OsuFruitsGraphics(game.fs)
	self.hud_textures = SkinTextures(game.fs)
	self.hp_bar = OsuHpBar(nil, self.hud_textures)
	self.progress = OsuRadialProgress({texture = "circularmetre"}, self.hud_textures)
	self.hyperdash_color = {1, 0, 0}
	self.hyperdash_fruit_color = {1, 0, 0}
end

---@param value string?
---@param fallback number[]
---@return number[]
local function parseColor(value, fallback)
	if not value then return fallback end
	local red, green, blue = value:match("^%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*$")
	if not red then return fallback end
	return {
		math.max(0, math.min(255, tonumber(red))) / 255,
		math.max(0, math.min(255, tonumber(green))) / 255,
		math.max(0, math.min(255, tonumber(blue))) / 255,
	}
end

function OsuFruitsRenderer:load()
	local skin = self.skin
	if self.skin_graphics.loaded and self.skin_graphics.skin == skin then return end
	self.skin_graphics:setSkin(skin)
	self.skin_graphics:load()
	local textures = self.hud_textures
	textures:setSkin(skin)
	textures:setFallbackArchive("resources/osu_default_assets.zip")
	local fonts = skin and skin.skin_ini.Fonts or {}
	local score, combo = fonts.ScorePrefix or "score", fonts.ComboPrefix or "score"
	textures:load(BitmapFont.getAssets(score))
	if combo ~= score then textures:load(BitmapFont.getAssets(combo)) end
	self.score_font = BitmapFont(textures, score, tonumber(fonts.ScoreOverlap))
	self.combo_font = BitmapFont(textures, combo, tonumber(fonts.ComboOverlap))
	self.hp_bar:load(self.api)
	self.hp_bar.display, self.hp_bar.initial = 1, false
	self.progress:load(self.api)
	local catch = skin and skin.skin_ini.CatchTheBeat
	self.hyperdash_color = parseColor(catch and catch.HyperDash, {1, 0, 0})
	self.hyperdash_fruit_color = parseColor(catch and catch.HyperDashFruit, self.hyperdash_color)
end

function OsuFruitsRenderer:unload()
	self.hp_bar:unload(self.api)
	self.progress:unload(self.api)
	self.hud_textures:unload()
	self.skin_graphics:unload()
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@return number scale
---@return number x
---@return number y
function OsuFruitsRenderer:getField(width, height)
	local scale = math.max(0.001, math.min(width / 640, height / 480))
	return scale, (width - 512 * scale) / 2, (height - 384 * scale) / 2
end

---@param x number Window x coordinate in drawable pixels
---@param y number Window y coordinate in drawable pixels
---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform
---@return number
---@return number
function OsuFruitsRenderer:toChart(x, y, width, height, transform)
	x, y = transform:inverseTransformPoint(x, y)
	local scale, ox, oy = self:getField(width, height)
	return (x - ox) / scale, (y - oy) / scale
end

---@param sprite rizu.gamemodes.catch.osu.OsuFruitsGraphics.Image?
---@param x number
---@param y number
---@param reference_size number
---@param alpha number
---@param color number[]?
---@param rotation number?
local function drawSprite(sprite, x, y, reference_size, alpha, color, rotation)
	if not sprite then return false end
	local image = sprite.image
	local width, height = TextureImage.dimensions(image)
	if width <= 1 or height <= 1 or reference_size <= 0 then return false end
	local scale = reference_size / width
	color = color or {1, 1, 1}
	love.graphics.setColor(color[1], color[2], color[3], alpha)
	TextureImage.draw(image, x, y, rotation or 0, scale, scale, width / 2, height / 2)
	return true
end

---@param rules rizu.gamemodes.catch.Rules
---@param time number
---@param sprites rizu.gamemodes.catch.osu.OsuFruitsGraphics.Images
---@param hyperdash_fruit_color number[]
local function drawObjects(rules, time, sprites, hyperdash_fruit_color)
	local objects = rules.objects
	local preempt = rules.preempt
	local fruit_size = 64 * (1 - 0.7 * ((rules.chart.data.circle_size - 5) / 5))
	-- Missed fruits keep falling for the short interval between the catcher
	-- line and the bottom edge of the 384px gamefield.
	local first_index = rules.next_index
	local fall_tail = preempt * (384 + fruit_size / 2 - 340) / 440
	while first_index > 1 and objects[first_index - 1].time >= time - fall_tail do
		first_index = first_index - 1
	end
	for index = first_index, #objects do
		local object = objects[index]
		local remaining = object.time - time
		if remaining > preempt then break end
		if rules.states[index] ~= "hit" then
			local progress = math.max(0, 1 - remaining / preempt)
			local x = object.x
			local y = -100 + 440 * progress
			local name, size_factor
			if object.kind == "tiny" then
				name, size_factor = "drop", 0.4
			elseif object.kind == "droplet" then
				name, size_factor = "drop", 0.8
			elseif object.kind == "banana" then
				name, size_factor = "bananas", 1 - 0.4 * progress
			else
				name, size_factor = fruits[(index - 1) % #fruits + 1], 1
			end
			local elapsed = preempt * progress
			local alpha = 1
			local fruit_sprites = sprites.fruits[name]
			local hyperdash = rules.hyper_targets[index] ~= nil
			local image = fruit_sprites and fruit_sprites.image
			local base_width = image and image.image:getWidth() * image.density or 128
			local sprite_size = base_width * fruit_size / 128 * size_factor
			if image then
				local rotation = object.kind == "banana" and elapsed * (0.5 + index % 3 * 0.15) or nil
				if hyperdash then
					local pulse = 1 + 0.12 * math.sin(elapsed * math.pi * 4)
					drawSprite(image, x, y, sprite_size * pulse, alpha, hyperdash_fruit_color, rotation)
				else
					drawSprite(image, x, y, sprite_size, alpha, nil, rotation)
				end
				if fruit_sprites.overlay then
					drawSprite(fruit_sprites.overlay, x, y, sprite_size, alpha)
				end
			else
				if object.kind == "tiny" then love.graphics.setColor(0.5, 0.8, 1, alpha)
				elseif object.kind == "droplet" then love.graphics.setColor(0.4, 0.7, 1, alpha)
				elseif object.kind == "banana" then love.graphics.setColor(1, 0.85, 0.2, alpha)
				else love.graphics.setColor(1, 0.4, 0.4, alpha) end
				love.graphics.circle("fill", x, y, math.max(2, sprite_size / 2))
			end
			if hyperdash then
				love.graphics.setColor(hyperdash_fruit_color[1], hyperdash_fruit_color[2], hyperdash_fruit_color[3], 0.85)
				love.graphics.setLineWidth(2)
				love.graphics.circle("line", x, y, sprite_size * 0.62)
			end
		end
	end
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform Maps viewport coordinates to drawable pixels
function OsuFruitsRenderer:draw(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu.gamemodes.catch.Engine?
	if not re or not re.rules then return end
	local rules = re.rules
	self:load()
	local scale, ox, oy = self:getField(width, height)
	local time = re.visual_info.time
	local sprites = self.skin_graphics.images

	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.setColor(0.04, 0.05, 0.08, 0.95)
	love.graphics.rectangle("fill", 0, 0, width, height)
	love.graphics.translate(ox, oy)
	love.graphics.scale(scale)

	drawObjects(rules, time, sprites, self.hyperdash_fruit_color)

	local catcher_frames = sprites.catcher.idle
	local last_event = rules.events[#rules.events]
	if last_event and not last_event.hit then
		catcher_frames = sprites.catcher.fail
	elseif rules.time < rules.hyper_until or rules:isDash() then
		catcher_frames = sprites.catcher.kiai
	end
	if #catcher_frames == 0 then catcher_frames = sprites.catcher.fail end
	if #catcher_frames > 0 then
		local framerate = self.skin_graphics.animation_framerate or #catcher_frames
		local frame = math.floor(math.max(0, time) * framerate) % #catcher_frames + 1
		local catcher_scale = 0.7 * (1 - 0.7 * ((rules.chart.data.circle_size - 5) / 5)) / 2
		local catcher = catcher_frames[frame]
		local sprite = catcher.image
		local width_px = sprite:getWidth()
		local factor = catcher_scale
		local tint = rules.time < rules.hyper_until and self.hyperdash_color or {1, 1, 1}
		love.graphics.setColor(tint[1], tint[2], tint[3], 1)
		TextureImage.draw(sprite, rules.x, 340 - 16 * catcher_scale,
			0, factor, factor, width_px / 2, 0)
	else
		if rules.time < rules.hyper_until then love.graphics.setColor(self.hyperdash_color)
		elseif rules:isDash() then love.graphics.setColor(1, 0.85, 0.2)
		else love.graphics.setColor(0.4, 1, 0.65) end
		love.graphics.setLineWidth(10)
		love.graphics.line(rules.x - rules.half_width, 340, rules.x + rules.half_width, 340)
	end
	love.graphics.pop()
end

---@param width number
---@param height number
---@param transform love.Transform
function OsuFruitsRenderer:drawHud(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu.gamemodes.catch.Engine?
	if not re or not re.rules then return end
	self:load()
	local scale = self:getField(width, height)
	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.scale(scale)
	self.hp_bar:draw()
	self:drawScore(re.rules, width / scale - 6, 0, self.score_font)
	self:drawCombo(re.rules, re.visual_info.time, 2, height / scale - 8, self.combo_font)
	love.graphics.pop()
end

return OsuFruitsRenderer
