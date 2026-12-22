local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")
local Sounds = require("ui.Sounds")

local test = {}

function test.load_mounts_sounds_archive(t)
	Sounds.load(Settings.createConfig(FakeFilesystem()))
	Sounds.load(Settings.createConfig(FakeFilesystem()))
	t:assert(love.filesystem.getInfo(Sounds.sounds_dir .. "/click.ogg", "file"))
	Sounds.settings = nil
end

---@param t testing.T
function test.direct_samples_follow_master_and_ui_volume(t)
	local settings = Settings.createConfig(FakeFilesystem())
	local volume = 0
	local cache = Sounds.cache
	Sounds.cache = {click = {setVolume = function(_, value) volume = value end}} --[[@as any]]
	Sounds.load(settings)
	settings:setNumber(Settings.keys.audio.volume_master, 0.5)
	settings:setNumber(Settings.keys.audio.volume_ui, 0.4)
	Sounds.cache = cache
	Sounds.settings = nil
	t:aeq(volume, 0.2, 1e-9)
end

return test
