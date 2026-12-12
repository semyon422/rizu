local ImageAtlasPacker = require("gui.packer.ImageAtlasPacker")
local SpriteGenerator = require("gui.SpriteGenerator.SpriteGenerator")
local SpriteDefinitions = require("ui.SpriteDefinitions")
local Path = require("Path")

---@alias ui.FontName string
---@alias ui.BMFontName string
---@alias ui.FontSize 16 | 24 | 36 | 46 | 58 | 72 | 128

---@class ui.Resources
---@field atlases love.Image[]
---@field sprites {[string]: gui.AtlasImage}
---@field images {[string]: love.Image}
---@field dpi number
---@field fonts {[string]: love.Font}
---@field bmfonts {[string]: love.Font}
---@field nine_slices {[string]: gui.NineSliceSprites}
local Resources = {}

Resources.ttf_font_fallback_path = "resources/fonts/NotoSansCJK-Regular.ttc"
Resources.ttf_font_paths = {
	regular = "resources/fonts/Rubik/Rubik-Regular.ttf",
	medium = "resources/fonts/Rubik/Rubik-Medium.ttf",
	bold = "resources/fonts/Rubik/Rubik-Bold.ttf",
	cjk_regular = "resources/fonts/ZenMaruGothic/ZenMaruGothic-Regular.ttf",
	cjk_bold = "resources/fonts/ZenMaruGothic/ZenMaruGothic-Bold.ttf",
}
Resources.bmfont_paths = {
	outline_regular = "resources/fonts/Rubik/RubikRegularOutline.fnt"
}

Resources.archive_path = "resources/yi/batch.zip"
Resources.images_dir = "ui_batch"
local mounted = false
Resources.fonts = {}
Resources.bmfonts = {}
Resources.font_scale = 1
Resources.ui_scale = 1

function Resources.load()
	-- Images do not depend on the language or settings: a UI reload reuses them, like the fonts.
	if Resources.atlases then return end
	if not mounted then
		local archive = assert(love.filesystem.newFileData(Resources.archive_path))
		mounted = assert(love.filesystem.mount(archive, Resources.images_dir))
	end
	local t = {} ---@type {[string]: love.ImageData}
	local getDirItems = love.filesystem.getDirectoryItems

	for _, item in ipairs(getDirItems(Resources.images_dir)) do ---@diagnostic disable-line
		---@cast item string
		local path = Path(Resources.images_dir) .. item
		if path:getExtension() == "png" then
			local name = assert(path:getName(true))
			t[name] = love.image.newImageData(tostring(path))
		end
	end

	local pixel = love.image.newImageData(1, 1)
	pixel:setPixel(0, 0, 1, 1, 1, 1)
	t.pixel = pixel

	Resources.images = {
		main_menu_bg = love.graphics.newImage(Resources.images_dir .. "/main_menu_bg.jpg"),
		-- Full screen, so loaded on its own: the loop above packs only pngs into the atlas.
		main_menu_bokeh = love.graphics.newImage("resources/yi/main_menu/bokeh.png"),
		main_menu_petals = love.graphics.newImage("resources/yi/main_menu/petals.png"),
	}

	local packer = ImageAtlasPacker()
	Resources.atlases, Resources.sprites = packer:pack(t)
	local generated_atlases, generated_sprites, generated_nine_slices = SpriteGenerator(SpriteDefinitions)
	for _, atlas in ipairs(generated_atlases) do
		Resources.atlases[#Resources.atlases + 1] = atlas
	end
	for name, sprite in pairs(generated_sprites) do
		Resources.sprites[name] = sprite
	end

	setmetatable(Resources.sprites, {
		__index = function(_self, key)
			error(("sprite `%s` does not exist"):format(key), 2)
		end
	})

	local s = Resources.sprites

	---@diagnostic disable
	Resources.nine_slices = {
		ns_rect = {
			s.ns_rect_lt, s.ns_rect_t, s.ns_rect_rt,
			s.ns_rect_l, s.ns_rect_c, s.ns_rect_r,
			s.ns_rect_lb, s.ns_rect_b, s.ns_rect_rb
		}
	}
	for name, sprites in pairs(generated_nine_slices) do
		Resources.nine_slices[name] = sprites
	end
	---@diagnostic enable
end

---@param v number
function Resources.setFontScale(v)
	-- Every resize sets it; reloading each font with its CJK fallback costs about 14ms a size.
	if v == Resources.font_scale then
		return
	end
	Resources.font_scale = v
	Resources.fonts = {}
end

---@param v number
function Resources.setUIScale(v)
	Resources.ui_scale = v
end

---@return number
function Resources.getUIScale()
	return Resources.ui_scale or 1
end

---@param name ui.FontName
---@param size ui.FontSize|integer
---@return love.Font
function Resources.getFont(name, size)
	---@cast name string
	---@cast size integer
	local key = name .. tostring(size)

	if not Resources.fonts[key] then
		local path = assert(Resources.ttf_font_paths[name], ("TTF font `%s` does not exist"):format(name))
		local object = love.graphics.newFont(path, size)
		local fallback = love.graphics.newFont(Resources.ttf_font_fallback_path, size)
		object:setFallbacks(fallback)
		Resources.fonts[key] = object
	end

	return Resources.fonts[key]
end

---@param name ui.BMFontName
---@return love.Font
function Resources.getBMFont(name)
	if not Resources.bmfonts[name] then
		local path = assert(Resources.bmfont_paths[name], ("BMFont `%s` does not exist"):format(name))
		Resources.bmfonts[name] = love.graphics.newFont(path)
	end
	return Resources.bmfonts[name]
end

return Resources
