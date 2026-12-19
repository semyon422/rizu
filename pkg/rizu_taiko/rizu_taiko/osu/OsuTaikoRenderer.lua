local Animations = require("rizu.skin.hud.Animations")
local BitmapFont = require("rizu.skin.BitmapFont")
local SkinTextures = require("rizu.skin.SkinTextures")
local TextureImage = require("rizu.skin.TextureImage")
local TaikoRenderer = require("rizu_taiko.render.TaikoRenderer")
local OsuTaikoSkinGraphics = require("rizu_taiko.osu.OsuTaikoSkinGraphics")

---@class rizu_taiko.osu.OsuTaikoRenderer : rizu_taiko.render.TaikoRenderer
---@operator call: rizu_taiko.osu.OsuTaikoRenderer
---@field skin rizu.skin.Skin?
---@field skin_graphics rizu_taiko.osu.OsuTaikoSkinGraphics
---@field score_state rizu.skin.hud.Animations.NumberState
---@field accuracy_state rizu.skin.hud.Animations.NumberState
local OsuTaikoRenderer = TaikoRenderer + {}

local WINDOW_HEIGHT, WINDOW_SPRITE_SCALE = 480, 480 / 768
local BAR_Y, BAR_HEIGHT = 135, 200 * WINDOW_SPRITE_SCALE
-- Stable derives GamefieldSpriteRatio from its 512px gamefield width and forced
-- Taiko CS=-3. Outer window scaling supplies WindowManager.Ratio separately.
local GAMEFIELD_SPRITE_SCALE = (512 / 8 * (1 - 0.7 * -3 / 5)) / 128
local HIT_CIRCLE_SIZE = 113
-- GamefieldWide uses osu!'s field offset: the 384px gamefield is placed 72px
-- below the top of the 480px window (75% of the 96px vertical remainder).
local HIT_X, HIT_Y = 160, 125 + 72

---@param image love.Image
---@param x number
---@param y number
---@param width_scale number
---@param height_scale number
---@param red number
---@param green number
---@param blue number
---@param alpha number
local function drawSkinCircle(image, x, y, width_scale, height_scale, red, green, blue, alpha)
	local width, height = TextureImage.dimensions(image)
	if width <= 1 or height <= 1 or width_scale <= 0 or height_scale <= 0 then return end
	love.graphics.setColor(red, green, blue, alpha)
	TextureImage.draw(image, x, y, 0, width_scale, height_scale, width / 2, height / 2)
end

---@param image love.Image
---@param left number
---@param right number
---@param y number
---@param flip_left boolean
local function drawDrum(image, left, right, y, flip_left)
	local d = WINDOW_SPRITE_SCALE
	local width = image:getWidth()
	love.graphics.setColor(1, 1, 1, 1)
	-- Flipping in stable keeps the sprite's bounding box in place.
	love.graphics.draw(image, left, y, 0, flip_left and -d or d, d, flip_left and width or 0)
	love.graphics.draw(image, right, y, 0, flip_left and d or -d, d, flip_left and 0 or width)
end

---@param game rizu.game.GameController
---@param skin rizu.skin.Skin?
function OsuTaikoRenderer:new(game, skin)
	TaikoRenderer.new(self, game)
	self.skin = skin
	self.score_state, self.accuracy_state = {}, {}
	self.skin_graphics = OsuTaikoSkinGraphics(game.fs)
	self.font_textures = SkinTextures(game.fs)
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@return number scale
---@return number logical_width
function OsuTaikoRenderer:getField(width, height)
	-- osu! scales its 640x480 coordinate space from viewport height, extending
	-- the logical width on widescreen rather than scaling the playfield to width.
	local scale = math.max(0.001, height / WINDOW_HEIGHT)
	return scale, width / scale
end

---@return number
function OsuTaikoRenderer:getWindowSpriteScale()
	return WINDOW_SPRITE_SCALE
end

---@return number
function OsuTaikoRenderer:getGamefieldSpriteScale()
	return GAMEFIELD_SPRITE_SCALE
end

---@param big boolean
---@return number
function OsuTaikoRenderer:getNoteSpriteScale(big)
	return self:getGamefieldSpriteScale() * (big and 1 or 0.65)
end

---@param field_width number
---@param image_width number
---@return number
function OsuTaikoRenderer:getStretchedSpriteScale(field_width, image_width)
	-- Stretch the loaded image's actual pixel width to this lane width.
	return field_width / image_width
end

---@param object_time number
---@param current_time number
---@param field_width number
---@param preempt number
---@return number x
---@return number y
function OsuTaikoRenderer:getNotePosition(object_time, current_time, field_width, preempt)
	local approach_distance = math.max(1, field_width - 40)
	return HIT_X + (object_time - current_time) * approach_distance / preempt, HIT_Y
end

function OsuTaikoRenderer:load()
	local skin = self.skin
	if self.skin_graphics.skin ~= skin or not self.skin_graphics.loaded then
		self.skin_graphics:setSkin(skin)
		self.skin_graphics:load()
		self.font_textures:setSkin(skin)
		self.font_textures:setFallbackArchive("resources/osu_default_assets.zip")
		local ini = skin and skin.skin_ini
		local version = ini and ini.General and ini.General.Version
		local images = self.skin_graphics.images
		local drum = images.drum_inner or images.drum_outer
		-- Some older skins ship full-height halves that overflow the bar at legacy offsets.
		self.modern_drum = (tonumber(version) or (version and math.huge or 1)) >= 2.1
			or (drum and drum:getHeight() * WINDOW_SPRITE_SCALE + 23 > BAR_HEIGHT)
		local fonts = ini and ini.Fonts or {}
		local score = fonts.ScorePrefix or "score"
		local combo = fonts.ComboPrefix or "score"
		self.font_textures:load(BitmapFont.getAssets(score))
		if combo ~= score then self.font_textures:load(BitmapFont.getAssets(combo)) end
		self.score_font = BitmapFont(self.font_textures, score, tonumber(fonts.ScoreOverlap))
		self.combo_font = BitmapFont(self.font_textures, combo, tonumber(fonts.ComboOverlap))
	end
end

---@param dt number
function OsuTaikoRenderer:updateHud(dt)
	local re = self.game.rhythm_engine
	---@cast re rizu_taiko.Engine?
	if not re or not re.rules then return end
	local rules = re.rules
	if self.hud_rules ~= rules then
		self.hud_rules = rules
		self.score_state.value, self.accuracy_state.value = nil, nil
	end
	Animations.number.osu.update(self.score_state, dt, rules.score, 0.75, 0.5)
	local percent = math.floor(rules.accuracy * 10000 + 0.5) / 100
	Animations.number.osu.update(self.accuracy_state, dt, percent, 0.5, 0.005)
end

---@param width number
---@param height number
---@param transform love.Transform
function OsuTaikoRenderer:drawHud(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu_taiko.Engine?
	if not re or not re.rules then return end
	self:load()
	local rules, time = re.rules, re.visual_info.time
	local field_scale, field_width = self:getField(width, height)
	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.scale(field_scale)
	local font = self.score_font
	local scale = WINDOW_SPRITE_SCALE * 0.96
	local _, digit_height = font:measure("00000000")
	local line = digit_height * scale
	local score = self.score_state.value or rules.score
	local accuracy = self.accuracy_state.value or rules.accuracy * 100
	font:draw(("%08d"):format(math.floor(score + 0.5)), scale, 0, field_width - 6)
	font:draw(("%05.2f%%"):format(accuracy), scale * 0.6, line * 1.8 + 3, field_width - 6)
	local age = time - rules.gain_time
	if age >= 0 and age < 0.42 then
		local fade = math.max(0, (age - 0.3) / 0.12) ^ 2
		local alpha = math.min(1, age / 0.06) * (1 - fade)
		local slide = 10 * math.max(0, 1 - age / 0.1) ^ 2
		font:draw(tostring(rules.last_gain), scale * 0.8, line - 30 * fade, field_width - 10 - slide, {1, 0, 0, alpha})
	end
	if rules.combo > 0 then
		local combo = tostring(rules.combo)
		local w, h = self.combo_font:measure(combo)
		self.combo_font:draw(combo, 0.5, BAR_Y + 76 - h * 0.5, 56 + w * 0.25)
	end
	love.graphics.pop()
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform Maps viewport coordinates to drawable pixels
function OsuTaikoRenderer:draw(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu_taiko.Engine?
	if not re or not re.rules then return end
	local rules = re.rules
	self:load()

	local scale, field_width = self:getField(width, height)
	local time = re.visual_info.time
	local images = self.skin_graphics.images

	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.setColor(0.04, 0.05, 0.08)
	love.graphics.rectangle("fill", 0, 0, width, height)
	love.graphics.scale(scale)

	-- The long bar spans the playfield. The osu! Taiko left bar/drum sits over it.
	local bar_left, bar_right = images.bar_left, images.bar_right
	if bar_right then
		local asset_width = bar_right:getWidth()
		love.graphics.setColor(1, 1, 1)
		love.graphics.draw(bar_right, 0, BAR_Y, 0,
			self:getStretchedSpriteScale(field_width, asset_width), self:getWindowSpriteScale())
	else
		love.graphics.setColor(0.12, 0.13, 0.16)
		love.graphics.rectangle("fill", 0, BAR_Y, field_width, BAR_HEIGHT)
	end
	-- Hit objects map (160, 125) through GamefieldWide's 72px field offset.
	if images.approachcircle then
		local ring_scale = GAMEFIELD_SPRITE_SCALE * 0.73
		drawSkinCircle(images.approachcircle, HIT_X, HIT_Y, ring_scale, ring_scale, 1, 1, 1, 180 / 255)
	end
	local target = images.taikobigcircle or images.taikohitcircle
	if target then
		local target_scale = GAMEFIELD_SPRITE_SCALE * 0.7
		drawSkinCircle(target, HIT_X, HIT_Y, target_scale, target_scale, 1, 1, 1, 120 / 255)
	elseif not images.approachcircle then
		love.graphics.setColor(1, 1, 1, 0.48)
		love.graphics.setLineWidth(2)
		love.graphics.circle("line", HIT_X, HIT_Y, HIT_CIRCLE_SIZE * self:getNoteSpriteScale(false) / 2)
	end

	-- Taiko notes travel right-to-left to the osu! reference hit location.
	for i = rules.first_index, #rules.objects do
		local object, state = rules.objects[i], rules.states[i]
		if time < state.visible_from then break end
		local x, y = self:getNotePosition(object.time, time, field_width, state.preempt)
		if x <= field_width + 120 and not (x < -120 and object.kind == "note") and not state.result then
			if object.kind == "note" then
				local asset_name = object.big and "taikobigcircle" or "taikohitcircle"
				local overlay_name = object.big and "taikobigcircleoverlay" or "taikohitcircleoverlay"
				local image, overlay = images[asset_name], images[overlay_name]
				local note_scale = self:getNoteSpriteScale(object.big)
				local red, green, blue = 235 / 255, 69 / 255, 44 / 255
				if object.color == "kat" then red, green, blue = 67 / 255, 142 / 255, 172 / 255 end
				local size = HIT_CIRCLE_SIZE * note_scale
				if image then
					drawSkinCircle(image, x, y, note_scale, note_scale, red, green, blue, 1)
					if overlay then
						drawSkinCircle(overlay, x, y, note_scale, note_scale, 1, 1, 1, 1)
					end
				else
					love.graphics.setColor(red, green, blue)
					love.graphics.circle("fill", x, y, size / 2)
				end
			else
				local end_x = self:getNotePosition(object.end_time, time, field_width, state.preempt)
				local left, right = math.max(x, 0), math.min(end_x, field_width + 80)
				if right > left then
					local middle, end_image = images.roll_middle, images.roll_end
					if middle and end_image then
						love.graphics.setColor(1, 1, 1)
						local iw, ih = middle:getDimensions()
						local middle_scale = self:getGamefieldSpriteScale()
						love.graphics.draw(middle, left, y - ih * middle_scale / 2, 0,
							self:getStretchedSpriteScale(right - left, iw), middle_scale)
						local ew, eh = end_image:getDimensions()
						local end_scale = self:getGamefieldSpriteScale()
						love.graphics.draw(end_image, right - ew * end_scale / 2,
							y - eh * end_scale / 2, 0, end_scale, end_scale)
					else
						love.graphics.setColor(object.kind == "roll" and 1 or 0.72,
							object.kind == "roll" and 0.67 or 0.35, 0.12)
						love.graphics.setLineWidth(HIT_CIRCLE_SIZE * GAMEFIELD_SPRITE_SCALE)
						love.graphics.line(left, y, right, y)
					end
				end
			end
		end
	end

	if bar_left then
		love.graphics.setColor(1, 1, 1)
		local left_scale = self:getWindowSpriteScale()
		love.graphics.draw(bar_left, 0, BAR_Y, 0, left_scale, left_scale)
	end

	local inner, outer = images.drum_inner, images.drum_outer
	if self.modern_drum then
		if inner then drawDrum(inner, 0, 56, BAR_Y, false) end
		if outer then drawDrum(outer, 0, 56, BAR_Y, true) end
	else
		if inner then drawDrum(inner, 18, 54, BAR_Y + 31, false) end
		if outer then drawDrum(outer, 8, 53, BAR_Y + 23, true) end
	end

	love.graphics.pop()
end

function OsuTaikoRenderer:unload()
	self.hud_rules = nil
	self.skin_graphics:unload()
	self.font_textures:unload()
end

return OsuTaikoRenderer
