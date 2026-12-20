local Resources = require("ui.Resources")

local test = {}

function test.load_mounts_batch_archive(t)
	if not love.graphics.isActive() then assert(love.window.setMode(1600, 900)) end
	Resources.load()
	Resources.load()
	t:assert(love.filesystem.getInfo(Resources.images_dir .. "/icon_x.png", "file"))
	t:assert(Resources.sprites.icon_x)
	t:assert(Resources.images.main_menu_bg)
end

return test
