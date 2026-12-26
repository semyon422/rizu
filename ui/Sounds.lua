local Path = require("Path")
local Playback = require("rizu.engine.audio.Playback")
local Sample = require("rizu.engine.audio.bass.Sample")
local Settings = require("rizu.config.Settings")

---@class ui.Sounds
local Sounds = {}
local mounted = false
local volume_thread ---@type love.Thread?
local unsubscribe = {} ---@type function[]
local sound_play_time = {} ---@type {[string]: number}
local min_time = 0.05
local files = {} ---@type {[string]: string}
Sounds.archive_path = "resources/ui/sounds.zip"
Sounds.sounds_dir = "ui_sounds"
Sounds.cache = {} ---@type {[string]: rizu.audio.bass.Sample}
---@type rizu.config.Config?
Sounds.settings = nil

---@return number
function Sounds.getVolume()
	local volume = 1
	if Sounds.settings then
		local keys = Settings.keys.audio
		volume = volume * Sounds.settings:getNumber(keys.volume_master) * Sounds.settings:getNumber(keys.volume_ui)
	end
	return volume
end

---@param settings rizu.config.Config
function Sounds.load(settings)
	if Sounds.settings == settings then return end
	Sounds.unload()
	if not mounted then
		local archive = assert(love.filesystem.newFileData(Sounds.archive_path))
		mounted = assert(love.filesystem.mount(archive, Sounds.sounds_dir))
	end
	Sounds.settings = settings
	local keys = Settings.keys.audio
	local function updateVolume()
		local volume = Sounds.getVolume()
		if Playback.thread then
			Playback.send({op = "ui_volume", volume = volume})
			volume_thread = Playback.thread
			return
		end
		for _, sound in pairs(Sounds.cache) do
			sound:setVolume(volume)
		end
	end
	unsubscribe[1] = settings:subscribeNumber(keys.volume_master, updateVolume)
	unsubscribe[2] = settings:subscribeNumber(keys.volume_ui, updateVolume)
	updateVolume()
end

---@param name string
---@return string
local function readSound(name)
	if not files[name] then
		files[name] = assert(love.filesystem.read(tostring(Path(Sounds.sounds_dir) .. name .. ".ogg")))
	end
	return files[name]
end

---@param name string
---@return rizu.audio.bass.Sample
function Sounds:loadSound(name)
	if Sounds.cache[name] then
		return Sounds.cache[name]
	end

	local source = Sample(readSound(name))
	source:setVolume(Sounds.getVolume())
	Sounds.cache[name] = source
	return source
end

function Sounds.unload()
	for _, cancel in ipairs(unsubscribe) do cancel() end
	unsubscribe = {}
	for _, sample in pairs(Sounds.cache) do sample:release() end
	Sounds.cache = {}
	Sounds.settings = nil
	volume_thread = nil
	sound_play_time = {}
end

---@param name string
---@param rate number?
function Sounds.play(name, rate)
	-- Silent until the UI loads, so views work without audio in tests.
	if not Sounds.settings then
		return
	end
	local now = love.timer.getTime()
	local last_time = sound_play_time[name] or -math.huge

	if now < last_time + min_time then
		return
	end

	sound_play_time[name] = now
	if Playback.thread then
		if volume_thread ~= Playback.thread then
			Playback.send({op = "ui_volume", volume = Sounds.getVolume()})
			volume_thread = Playback.thread
		end
		Playback.send({op = "ui", name = name, data = readSound(name), pitch = rate})
		return
	end
	local sound = Sounds:loadSound(name)
	sound:stop()
	sound:setRate(rate or 1)
	sound:play()
end

return Sounds
