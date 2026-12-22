local FakeFilesystem = require("fs.FakeFilesystem")
local SkinTextures = require("rizu.skin.SkinTextures")

local test = {}

---@param t testing.T
function test.resolves_skin_assets_case_insensitively_and_keeps_nested_image_maps(t)
	local graphics = SkinTextures(FakeFilesystem(), {
		path = "skins/example",
		files = {
			"MANIA-KEY1@2X.PNG",
			"Notes/blue.png",
			"Notes/blue-0.png",
			"Notes/blue-1@2x.png",
			"notes/blue-2.png",
			"elsewhere/blue-3.png",
		},
	})

	t:eq(graphics:findAsset("mania-key1"), "skins/example/MANIA-KEY1@2X.PNG")
	t:eq(graphics:findAsset("Notes\\blue"), "skins/example/Notes/blue.png")
	t:tdeq(graphics:findAnimationAssets("Notes\\blue"), {
		{index = 0, path = "skins/example/Notes/blue-0.png", high_density = false},
		{index = 1, path = "skins/example/Notes/blue-1@2x.png", high_density = true},
		{index = 2, path = "skins/example/notes/blue-2.png", high_density = false},
	})
end

function test.finds_animated_long_note_frames_starting_at_zero(t)
	local graphics = SkinTextures(FakeFilesystem(), {
		path = "skins/example",
		files = {"mania-note1L-0.png", "mania-note1L-1.png", "mania-note1L-2.png"},
	})
	t:tdeq(graphics:findAnimationAssets("mania-note1L"), {
		{index = 0, path = "skins/example/mania-note1L-0.png", high_density = false},
		{index = 1, path = "skins/example/mania-note1L-1.png", high_density = false},
		{index = 2, path = "skins/example/mania-note1L-2.png", high_density = false},
	})
end

function test.preloads_skin_png_assets_once_during_load(t)
	local fs = FakeFilesystem()
	fs:createDirectory("skins/example/notes")
	fs:write("skins/example/notes/blue.png", "blue")
	fs:write("skins/example/mania-key1@2x.PNG", "key")
	fs:write("skins/example/ui-button.png", "ui")
	fs:write("skins/example/hitsound.wav", "sound")
	local graphics = SkinTextures(fs, {
		path = "skins/example",
		files = {"notes/blue.png", "mania-key1@2x.PNG", "ui-button.png", "hitsound.wav"},
	})

	local previous_new_image = love.graphics.newImage
	local previous_new_file_data = love.filesystem.newFileData
	local loaded = {}
	love.filesystem.newFileData = function(content) return content end
	love.graphics.newImage = function(data)
		loaded[#loaded + 1] = data
		return {
			getWidth = function() return 16 end,
			getHeight = function() return 16 end,
			release = function() end,
		}
	end

	local ok, err = xpcall(function()
		graphics:load({{name = "mania-key1"}, {name = "notes/blue"}})
		t:tdeq(loaded, {"key", "blue"})
		t:eq(graphics.images["skins/example/mania-key1@2x.PNG"]:getWidth(), 16)
		local before = #loaded
		graphics:getFrames("notes/blue")
		graphics:getFrames("mania-key1")
		t:eq(#loaded, before)
		t:eq(graphics.images["skins/example/ui-button.png"], nil)
	end, debug.traceback)

	love.graphics.newImage = previous_new_image
	love.filesystem.newFileData = previous_new_file_data
	graphics:unload()
	if not ok then error(err) end
end

---@param t testing.T
function test.preserves_osu_image_density_when_decoding_through_image_data(t)
	local fs = FakeFilesystem()
	fs:createDirectory("skins/example")
	fs:write("skins/example/mania-key1@2x.png", "key")
	local graphics = SkinTextures(fs, {
		path = "skins/example",
		files = {"mania-key1@2x.png"},
	})
	local previous = {
		newFileData = love.filesystem.newFileData,
		newImage = love.graphics.newImage,
		newImageData = love.image.newImageData,
		getSystemLimits = love.graphics.getSystemLimits,
	}
	local image_data = {
		getDimensions = function() return 16, 16 end,
		release = function() end,
	}
	local image = {
		getDimensions = function() return 8, 8 end,
		release = function() end,
	}
	local image_settings
	love.filesystem.newFileData = function(content) return content end
	love.image.newImageData = function() return image_data end
	love.graphics.getSystemLimits = function() return {texturesize = 16384} end
	love.graphics.newImage = function(_, settings)
		image_settings = settings
		return image
	end

	local ok, err = xpcall(function()
		local loaded = graphics:getFrames("mania-key1")[1]
		t:eq(loaded, image)
		t:eq(image_settings.dpiscale, 2)
	end, debug.traceback)
	for name, value in pairs(previous) do
		if name == "newFileData" then love.filesystem[name] = value
		elseif name == "newImageData" then love.image[name] = value
		else love.graphics[name] = value end
	end
	graphics:unload()
	if not ok then error(err) end
end
function test.loads_missing_assets_from_zip_without_overriding_skin_assets(t)
	local ZipFilesystem = require("fs.ZipFilesystem")
	local archive = ZipFilesystem()
	archive:write("mania-key1@2x.png", "default-key")
	archive:write("mania-note1L@2x.png", "default-body")
	archive:write("mania-note1L-0@2x.png", "default-body-0")
	archive:write("mania-note1L-1@2x.png", "default-body-1")
	archive:write("mania-hit300g-0@2x.png", "default-judge")
	archive:write("mania-stage-left@2x.png", "default-stage")
	archive:write("score-0@2x.png", "default-digit")
	local archive_data = archive:save()
	local fs = FakeFilesystem()
	fs:createDirectory("skins/example")
	fs:write("skins/example/MANIA-KEY1.PNG", "skin-key")
	fs:write("skins/example/mania-hit300g.png", "skin-static-judge")
	fs:write("skins/example/mania-note1L-0.png", "skin-body-0")
	fs:write("skins/example/mania-note1L-1.png", "skin-body-1")
	local skin = {path = "skins/example", files = {
		"MANIA-KEY1.PNG", "mania-hit300g.png", "mania-note1L-0.png", "mania-note1L-1.png",
	}}
	local graphics = SkinTextures(fs, skin)
	local previous_read = love.filesystem.read
	local previous_new_image = love.graphics.newImage
	local previous_new_file_data = love.filesystem.newFileData
	local reads, loaded, released = 0, {}, 0
	love.filesystem.read = function(path)
		t:eq(path, "test-mania-fallback.zip")
		reads = reads + 1
		return archive_data
	end
	love.filesystem.newFileData = function(content) return content end
	love.graphics.newImage = function(data)
		loaded[#loaded + 1] = data
		return {
			data = data,
			getWidth = function() return 16 end,
			getHeight = function() return 16 end,
			release = function() released = released + 1 end,
		}
	end
	local ok, err = xpcall(function()
		graphics:setFallbackArchive("test-mania-fallback.zip")
		t:eq(reads, 1)
		t:eq(graphics:findAsset("mania-key1"), "skins/example/MANIA-KEY1.PNG")
		t:eq(graphics:findAsset("mania-stage-left"), "test-mania-fallback.zip/mania-stage-left@2x.png")
		graphics:load({{name = "mania-key1"}, {name = "mania-note1L", animation = true},
			{name = "mania-hit300g", animation = true},
			{name = "missing-custom-stage", fallback = "mania-stage-left"},
			{name = "custom-0", fallback = "score-0"}})
		t:tdeq(loaded, {"skin-key", "skin-body-0", "skin-body-1", "skin-static-judge", "default-stage", "default-digit"})
		local key = graphics:getFrames("mania-key1")[1]
		local stage = graphics:getFrames("missing-custom-stage", "mania-stage-left")[1]
		t:eq(graphics:getImageDensity(key), 1)
		t:eq(graphics:getImageDensity(stage), 2)
		t:eq(#graphics:getAnimationFrames("mania-note1L"), 2)
		t:eq(#graphics:getAnimationFrames("mania-hit300g"), 1)
		t:eq(#graphics:getFrames("not-in-skin-or-archive"), 0)
		t:eq(#loaded, 6)
		graphics:unload()
		t:eq(released, 6)
		graphics:setSkin(nil)
		graphics:load({{name = "mania-hit300g", animation = true}, {name = "mania-key1"}})
		t:eq(loaded[7], "default-judge")
		t:eq(loaded[8], "default-key")
		t:eq(reads, 1)
		local second = SkinTextures(fs)
		second:setFallbackArchive("test-mania-fallback.zip")
		t:eq(reads, 1)
	end, debug.traceback)
	love.filesystem.read = previous_read
	love.graphics.newImage = previous_new_image
	love.filesystem.newFileData = previous_new_file_data
	graphics:unload()
	if not ok then error(err) end
end

function test.loads_oversized_skin_hold_body_instead_of_falling_back(t)
	local fs = FakeFilesystem()
	fs:createDirectory("skins/example")
	fs:write("skins/example/mania-note1L.png", "body")
	local graphics = SkinTextures(fs, {
		path = "skins/example",
		files = {"mania-note1L.png"},
	})
	local image = {
		getDimensions = function() return 128, 16384 end,
		release = function() end,
	}
	local decoded = {
		getDimensions = function() return 128, 40000 end,
		getWidth = function() return 128 end,
		getHeight = function() return 40000 end,
		release = function() end,
	}
	local limited = {
		getDimensions = function() return 128, 16384 end,
		getWidth = function() return 128 end,
		getHeight = function() return 16384 end,
		paste = function() end,
		release = function() end,
	}
	local previous = {
		newFileData = love.filesystem.newFileData,
		newImage = love.graphics.newImage,
		newImageData = love.image.newImageData,
		getSystemLimits = love.graphics.getSystemLimits,
	}
	love.filesystem.newFileData = function() return {kind = "file"} end
	love.graphics.newImage = function(data)
		if data.kind == "file" then error("texture is too large") end
		return image
	end
	love.image.newImageData = function(width_or_data)
		if type(width_or_data) == "number" then return limited end
		return decoded
	end
	love.graphics.getSystemLimits = function() return {texturesize = 16384} end

	local ok, err = xpcall(function()
		local frames = graphics:getAnimationFrames("mania-note1L")
		t:eq(frames[1], image)
	end, debug.traceback)
	for name, value in pairs(previous) do
		if name == "newFileData" then love.filesystem[name] = value
		elseif name == "newImageData" then love.image[name] = value
		else love.graphics[name] = value end
	end
	graphics:unload()
	if not ok then error(err) end
end

---@param t testing.T
function test.thumbnails_shrink_huge_textures_to_fit(t)
	local SkinAtlas = require("rizu.skin.SkinAtlas")
	local source = love.image.newImageData(400, 200)
	source:mapPixel(function(x) return x < 200 and 1 or 0, 0, x >= 200 and 1 or 0, 1 end)
	local thumbnail = assert(SkinAtlas.loadThumbnail(function() return source end, "big.png", 128))
	t:tdeq({thumbnail:getDimensions()}, {128, 64})
	t:tdeq({thumbnail:getPixel(10, 10)}, {1, 0, 0, 1})
	t:tdeq({thumbnail:getPixel(120, 10)}, {0, 0, 1, 1})
	local small = love.image.newImageData(16, 16)
	t:eq(SkinAtlas.loadThumbnail(function() return small end, "small.png", 128), small) -- kept as it is
	t:eq(SkinAtlas.loadThumbnail(function() end, "missing.png", 128), nil)
	thumbnail:release()
	small:release()
end

---@param t testing.T
function test.thumbnails_are_made_on_the_spot_when_no_thread_can_read_the_skin(t)
	local fs = FakeFilesystem()
	fs:createDirectory("skins/example")
	local source = love.image.newImageData(4, 4)
	fs:write("skins/example/glow-0.png", source:encode("png"):getString())
	local graphics = SkinTextures(fs, {path = "skins/example", files = {"glow-0.png"}})
	local thumbnail = graphics:loadThumbnail("glow", 128) -- an animation shows its first frame
	t:eq(thumbnail.done, true)
	local data = assert(thumbnail.result[1])
	t:tdeq({data:getDimensions()}, {4, 4})
	t:eq(next(graphics.images), nil) -- outside the caches
	t:eq(graphics:loadThumbnail("missing", 128).result[1], nil)
	data:release()
	source:release()
end

---@param t testing.T
function test.decodes_skin_png_with_bad_metadata_checksum(t)
	local fs = FakeFilesystem()
	fs:createDirectory("FourKay")
	local source = love.image.newImageData(2, 3)
	local png = source:encode("png"):getString()
	source:release()
	-- Insert an ancillary chunk with a bad CRC after IHDR.
	local chunk = "\0\0\0\3tEXtk\0v\0\0\0\0"
	fs:write("FourKay/Arrow0.png", png:sub(1, 33) .. chunk .. png:sub(34))
	local data = assert(SkinTextures(fs):loadImageData("FourKay/Arrow0.png"))
	t:tdeq({data:getDimensions()}, {2, 3})
	data:release()
end

return test
