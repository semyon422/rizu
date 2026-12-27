local class = require("class")
local ffi = require("ffi")
local Playback = require("rizu.engine.audio.Playback")
local Settings = require("rizu.config.Settings")

---@class rizu.preview.ThreadedPlayer
---@operator call: rizu.preview.ThreadedPlayer
---@field id integer?
---@field fft ffi.cdata*?
local ThreadedPlayer = class()

local next_id = 0

---@param settings rizu.config.Config
function ThreadedPlayer:new(settings)
	self.settings = settings
	self.rate = 1
	self.volume = 1
end

---@param path_or_data string
---@param dir string?
---@return true?
---@return string?
function ThreadedPlayer:load(path_or_data, dir)
	if not Playback.thread then return nil, "Audio worker unavailable" end
	next_id = next_id + 1
	self.id = next_id
	self.data, self.dir = path_or_data, dir
	self.playing = false
	self.position = 0
	self.serial = 0
	local keys = Settings.keys.audio
	self.volume = self.settings:getNumber(keys.volume_master) * self.settings:getNumber(keys.volume_music)
	Playback.send({
		op = "preview", id = self.id, data = path_or_data, dir = dir, rate = self.rate,
		volume = self.volume, fft = self.fft_size,
		tempo = dir ~= nil and self.settings:getChoice(keys.mode_primary) == "bass_fx_tempo",
	})
	return true
end

---@param position number
function ThreadedPlayer:reload(position)
	if not self.id then return end
	local playing, volume = self.playing, self.volume
	self:load(self.data, self.dir)
	self:setVolume(volume)
	self:seek(position)
	if playing then self:resume() end
end

function ThreadedPlayer:stop()
	if self.id then
		Playback.send({op = "preview_stop", id = self.id})
		self.id = nil
		self.data, self.dir = nil, nil
	end
end

ThreadedPlayer.release = ThreadedPlayer.stop

---@return string?
function ThreadedPlayer:update()
	Playback.poll()
	local preview = Playback.state and Playback.state.preview
	if preview and preview.id == self.id then return preview.error end
end

function ThreadedPlayer:pause()
	if self.id and self.playing then
		self.playing = false
		Playback.send({op = "preview_pause", id = self.id})
	end
end

function ThreadedPlayer:resume()
	if self.id and not self.playing then
		self.playing = true
		Playback.send({op = "preview_play", id = self.id})
	end
end

---@param time number
function ThreadedPlayer:seek(time)
	self.position = time
	if self.id then
		self.serial = self.serial + 1
		Playback.send({op = "preview_seek", id = self.id, position = time, serial = self.serial})
	end
end

---@param volume number
function ThreadedPlayer:setVolume(volume)
	self.volume = volume
	if self.id then Playback.send({op = "preview_volume", id = self.id, volume = volume}) end
end

---@param rate number
function ThreadedPlayer:setRate(rate)
	self.rate = rate
	if self.id then Playback.send({op = "preview_rate", id = self.id, rate = rate}) end
end

---@return number, number
function ThreadedPlayer:getRange()
	local preview = Playback.state and Playback.state.preview
	if preview and preview.id == self.id then return preview.start, preview.finish end
	return 0, 0
end

---@return number
function ThreadedPlayer:getPosition()
	local state = Playback.state
	local preview = state and state.preview
	if not state or not preview or preview.id ~= self.id or preview.serial ~= self.serial then
		return self.position or 0
	end
	if not self.playing or preview.rate == 0 then return preview.position end
	return preview.position + (love.timer.getTime() - state.timestamp) * preview.rate
end

---@param size integer
function ThreadedPlayer:setFFTSize(size)
	self.fft_size = size
	self.fft = ffi.new("float[?]", size / 2)
	if self.id then Playback.send({op = "preview_fft", id = self.id, size = size}) end
end

---@return ffi.cdata*?
function ThreadedPlayer:getFFT()
	local preview = Playback.state and Playback.state.preview
	if self.fft and preview and preview.id == self.id and preview.fft and #preview.fft == self.fft_size * 2 then
		ffi.copy(self.fft, preview.fft, #preview.fft)
		return self.fft
	end
end

return ThreadedPlayer
