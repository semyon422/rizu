local Animations = require("rizu.skin.hud.Animations")
local BitmapFont = require("rizu.skin.BitmapFont")
local OsuHpBar = require("rizu.skin.hud.elements.OsuHpBar")
local SkinTextures = require("rizu.skin.SkinTextures")
local TextureImage = require("rizu.skin.TextureImage")
local TaikoRenderer = require("rizu.gamemodes.taiko.render.TaikoRenderer")
local OsuTaikoSkinGraphics = require("rizu.gamemodes.taiko.osu.OsuTaikoSkinGraphics")

---@class rizu.gamemodes.taiko.osu.OsuTaikoRenderer : rizu.gamemodes.taiko.render.TaikoRenderer
---@operator call: rizu.gamemodes.taiko.osu.OsuTaikoRenderer
---@field skin rizu.skin.Skin?
---@field skin_graphics rizu.gamemodes.taiko.osu.OsuTaikoSkinGraphics
---@field score_state rizu.skin.hud.Animations.NumberState
---@field accuracy_state rizu.skin.hud.Animations.NumberState
---@field slider love.Image?
---@field slider_quad love.Quad?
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
local FLIGHT_DURATION = 0.48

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
---@param x number
---@param y number
---@param flipped boolean
local function drawDrumButton(image, x, y, flipped)
	local d = WINDOW_SPRITE_SCALE
	love.graphics.setColor(1, 1, 1, 1)
	-- Flipping in stable keeps the sprite's bounding box in place.
	love.graphics.draw(image, x, y, 0, flipped and -d or d, d, flipped and image:getWidth() or 0)
end

---@param textures rizu.skin.SkinTextures
---@param name string
---@return rizu.skin.SkinTextures.Image[]
local function loadMascot(textures, name)
	---@type rizu.skin.SkinTextures.Image[]
	local frames = {}
	-- Pippidon uses an undashed frame suffix in stable.
	while true do
		local frame = textures:getFrames(name .. #frames)[1]
		if not frame then break end
		frames[#frames + 1] = frame
	end
	if #frames > 0 then return frames end
	return textures:getAnimationFrames(name)
end

---@param game rizu.game.GameController
---@param skin rizu.skin.Skin?
function OsuTaikoRenderer:new(game, skin)
	TaikoRenderer.new(self, game)
	self.skin = skin
	self.score_state, self.accuracy_state = {}, {}
	self.skin_graphics = OsuTaikoSkinGraphics(game.fs)
	self.skin_textures = SkinTextures(game.fs)
	self.hp_bar = OsuHpBar(nil, self.skin_textures)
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
		local textures = self.skin_textures
		textures:setSkin(skin)
		textures:setFallbackArchive("resources/osu_default_assets.zip")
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
		textures:load(BitmapFont.getAssets(score))
		if combo ~= score then textures:load(BitmapFont.getAssets(combo)) end
		self.score_font = BitmapFont(textures, score, tonumber(fonts.ScoreOverlap))
		self.combo_font = BitmapFont(textures, combo, tonumber(fonts.ComboOverlap))
		self.hp_bar:load(self.api)
		self.hp_bar.initial = false
		if self.slider_quad then self.slider_quad:release() end
		local slider = textures:getFrames("taiko-slider")[1] --[[@as love.Image?]]
		self.slider, self.slider_quad = nil, nil
		if slider and slider:getWidth() > 1 and slider:getHeight() > 1 then
			slider:setWrap("repeat", "clamp")
			self.slider = slider
			self.slider_quad = love.graphics.newQuad(0, 0, 1, 1, slider:getDimensions())
		end
		self.mascot_idle = loadMascot(textures, "pippidonidle")
		self.mascot_kiai = loadMascot(textures, "pippidonkiai")
	end
end

---@param dt number
function OsuTaikoRenderer:updateHud(dt)
	local re = self.game.rhythm_engine
	---@cast re rizu.gamemodes.taiko.Engine?
	if not re or not re.rules then return end
	local rules = re.rules
	if self.hud_rules ~= rules then
		self.hud_rules = rules
		self.hp_bar.display, self.hp_bar.initial = 0, false
		self.score_state.value, self.accuracy_state.value = nil, nil
	end
	self.hp_bar:update(dt, self.api)
	Animations.number.osu.update(self.score_state, dt, rules.score, 0.75, 0.5)
	local percent = math.floor(rules.accuracy * 10000 + 0.5) / 100
	Animations.number.osu.update(self.accuracy_state, dt, percent, 0.5, 0.005)
end

---@param width number
---@param height number
---@param transform love.Transform
function OsuTaikoRenderer:drawHud(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu.gamemodes.taiko.Engine?
	if not re or not re.rules then return end
	self:load()
	local rules, time = re.rules, re.visual_info.time
	local field_scale, field_width = self:getField(width, height)
	love.graphics.push("all")
	love.graphics.applyTransform(transform)
	love.graphics.scale(field_scale)
	self.hp_bar.time = time
	self.hp_bar:draw()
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

---@param field_width number
---@param time number
function OsuTaikoRenderer:drawSlider(field_width, time)
	local slider, quad = self.slider, self.slider_quad
	local speed = 1400 / 34.4
	if slider and quad then
		local width, height = slider:getDimensions()
		local scale = BAR_Y / height
		quad:setViewport((time * speed / scale) % width, 0, field_width / scale, height, width, height)
		love.graphics.draw(slider, quad, 0, 0, 0, scale, scale)
		return
	end
	love.graphics.setColor(0.09, 0.13, 0.18)
	love.graphics.rectangle("fill", 0, 0, field_width, BAR_Y)
end

---@param rules rizu.gamemodes.taiko.Rules
---@param time number
function OsuTaikoRenderer:drawMascot(rules, time)
	local i = rules.timing_index
	local object, state = rules.objects[i], rules.states[i]
	local beat = time / (state and state.beat_duration or 0.5)
	local kiai = object and time >= object.time and object.kiai
	local frames = kiai and #self.mascot_kiai > 0 and self.mascot_kiai or self.mascot_idle
	local frame = #frames > 0 and frames[math.floor(beat) % #frames + 1]
	if not frame then return end
	local _, height = TextureImage.dimensions(frame)
	local scale = self:getWindowSpriteScale() * 0.6
	love.graphics.setColor(1, 1, 1)
	TextureImage.draw(frame, 0, BAR_Y + 25, 0, scale, scale, 0, height)
end

---@param object chart.osu.TaikoObject
---@param x number
---@param y number
---@param scale number
---@param alpha number
function OsuTaikoRenderer:drawNote(object, x, y, scale, alpha)
	local images = self.skin_graphics.images
	local image, overlay = images.taikohitcircle, images.taikohitcircleoverlay
	if object.big then image, overlay = images.taikobigcircle, images.taikobigcircleoverlay end
	local red, green, blue = 235 / 255, 69 / 255, 44 / 255
	if object.color == "kat" then red, green, blue = 67 / 255, 142 / 255, 172 / 255 end
	if image then
		drawSkinCircle(image, x, y, scale, scale, red, green, blue, alpha)
		if overlay then drawSkinCircle(overlay, x, y, scale, scale, 1, 1, 1, alpha) end
	else
		love.graphics.setColor(red, green, blue, alpha)
		love.graphics.circle("fill", x, y, HIT_CIRCLE_SIZE * scale / 2)
	end
end

---@param width number Gameplay viewport width in drawable pixels
---@param height number Gameplay viewport height in drawable pixels
---@param transform love.Transform Maps viewport coordinates to drawable pixels
function OsuTaikoRenderer:draw(width, height, transform)
	local re = self.game.rhythm_engine
	---@cast re rizu.gamemodes.taiko.Engine?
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
	love.graphics.setColor(1, 1, 1)
	self:drawSlider(field_width, time)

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
				if not state.first_time then
					self:drawNote(object, x, y, self:getNoteSpriteScale(object.big), 1)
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
	local buttons = rules.buttons
	local modern = self.modern_drum
	if not bar_left and not inner and not outer then
		love.graphics.setColor(0.18, 0.21, 0.26)
		love.graphics.rectangle("fill", 4, BAR_Y + 16, 104, 55, 9)
		for position, button in ipairs({3, 1, 2, 4}) do
			local inner_button = button <= 2
			local brightness = buttons[button] and 1 or 0.35
			love.graphics.setColor((inner_button and 0.92 or 0.26) * brightness,
				(inner_button and 0.27 or 0.56) * brightness, (inner_button and 0.17 or 0.67) * brightness)
			love.graphics.circle("fill", 20 + 24 * (position - 1), BAR_Y + 43, 9)
		end
	end
	if inner then
		local y = BAR_Y + (modern and 0 or 31)
		if buttons[1] then drawDrumButton(inner, modern and 0 or 18, y, false) end
		if buttons[2] then drawDrumButton(inner, modern and 56 or 54, y, true) end
	end
	if outer then
		local y = BAR_Y + (modern and 0 or 23)
		if buttons[3] then drawDrumButton(outer, modern and 0 or 8, y, true) end
		if buttons[4] then drawDrumButton(outer, modern and 56 or 53, y, false) end
	end

	self:drawMascot(rules, time)
	for i = #rules.note_hits, 1, -1 do
		local hit = rules.note_hits[i]
		local progress = (time - hit.time) / FLIGHT_DURATION
		if progress >= 1 then break end
		if progress >= 0 then
			local object = rules.objects[hit.index]
			local travel = 1 - (1 - progress) ^ 2
			local note_scale = self:getNoteSpriteScale(object.big) * (1 - 0.65 * travel)
			self:drawNote(object, HIT_X - 115 * travel, HIT_Y - 165 * travel,
				note_scale, math.min(1, 2 * (1 - progress)))
		end
	end
	love.graphics.pop()
end

function OsuTaikoRenderer:unload()
	self.hud_rules = nil
	self.skin_graphics:unload()
	self.hp_bar:unload()
	self.skin_textures:unload()
	if self.slider_quad then self.slider_quad:release() end
	self.slider, self.slider_quad = nil, nil
	self.mascot_idle, self.mascot_kiai = {}, {}
end

return OsuTaikoRenderer
