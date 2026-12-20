local FakeFilesystem = require("fs.FakeFilesystem")
local OsuTaikoSkinGraphics = require("rizu.gamemodes.taiko.osu.OsuTaikoSkinGraphics")

local test = {}

---@param t testing.T
function test.finds_taiko_assets_case_insensitively_preferring_high_density_root_files(t)
	local graphics = OsuTaikoSkinGraphics(FakeFilesystem(), {
		path = "skins/example",
		format = "osu",
		files = {
			"TaikoHitCircle.png",
			"taikohitcircleoverlay-0.png",
			"taikobigcircleoverlay-0@2x.png",
			"approachcircle.png",
			"taikohitcircle@2x.PNG",
			"taiko-roll-middle.png",
			"Textures/taiko-bar-left.png",
			"TAIKO-BAR-LEFT.PNG",
		},
	})

	t:eq(graphics:findAsset("taikohitcircle"), "skins/example/taikohitcircle@2x.PNG")
	t:eq(graphics:findAsset("taikohitcircleoverlay"), "skins/example/taikohitcircleoverlay-0.png")
	t:eq(graphics:findAsset("taikobigcircleoverlay"), "skins/example/taikobigcircleoverlay-0@2x.png")
	t:eq(graphics:findAsset("approachcircle"), "skins/example/approachcircle.png")
	t:eq(graphics:findAsset("roll_middle"), "skins/example/taiko-roll-middle.png")
	t:eq(graphics:findAsset("bar_left"), "skins/example/TAIKO-BAR-LEFT.PNG")
	t:eq(graphics:findAsset("missing"), nil)
end

return test
