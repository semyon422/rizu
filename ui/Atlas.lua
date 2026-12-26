local AtlasImage = require("gui.AtlasImage")
local HorizontalSlice = require("gui.HorizontalSlice")

---@class ui.Atlas
---@field texture love.Image?
---@field pixel gui.AtlasImage
---@field strips table<string, gui.HorizontalSlice>
---@field sprites table<string, gui.AtlasImage>
local Atlas = {strips = {}, sprites = {}}

---@class ui.AtlasEntry
---@field [1] integer
---@field tint gui.Color?
---@field horizontal [integer, integer, integer]?

function Atlas.load()
	if Atlas.texture then return end
	local data = require("ui.AtlasData")
	local texture = love.graphics.newImage("resources/ui/atlas.png", {dpiscale = 1})
	texture:setFilter("linear", "linear")
	texture:setWrap("clamp", "clamp")
	local aw, ah = texture:getDimensions()
	local quads = {} ---@type gui.AtlasImage[]
	for i, box in ipairs(data.quads) do
		quads[i] = AtlasImage(texture, love.graphics.newQuad(box[1], box[2], box[3], box[4], aw, ah))
	end
	Atlas.pixel = quads[data.sprites.pixel[1]]
	for name, entry in pairs(data.sprites) do
		---@cast entry ui.AtlasEntry
		local strip = entry.horizontal
		if strip then
			Atlas.strips[name] = HorizontalSlice(quads[strip[1]], quads[strip[2]], quads[strip[3]], entry.tint)
		else
			local region = quads[entry[1]]
			if entry.tint then
				local sprite = AtlasImage(texture, region.quad)
				sprite.tint = entry.tint
				region = sprite
			end
			Atlas.sprites[name] = region
		end
	end
	Atlas.texture = texture
end

function Atlas.unload()
	if not Atlas.texture then return end
	Atlas.texture:release()
	Atlas.texture = nil
	Atlas.strips = {}
	Atlas.sprites = {}
	Atlas.pixel = nil --[[@as gui.AtlasImage]]
end

return Atlas
