local class = require("class")
local Updater = require("rizu.update.Updater")
local UpdaterIO = require("rizu.update.UpdaterIO")
local UpdateView = require("rizu.update.UpdateView")
local NetworkService = require("rizu.net.NetworkService")
local ConfigModel = require("sphere.persistence.ConfigModel")
local WindowModel = require("rizu.app.WindowModel")
local Settings = require("rizu.config.Settings")
local thread = require("thread")
local delay = require("delay")

---@class rizu.update.UpdateController
---@operator call: rizu.update.UpdateController
---@field network rizu.NetworkService
local UpdateController = class()

---@param network rizu.NetworkService?
function UpdateController:new(network)
	self.network = network or NetworkService()
	self.updater = Updater(UpdaterIO(self.network))
	self.configModel = ConfigModel()
	local LoveFilesystem = require("fs.LoveFilesystem")
	self.settings = Settings.createConfig(LoveFilesystem())
	self.windowModel = WindowModel(self.settings)
end

---@return boolean?
function UpdateController:runAsync()
	local configs = self.configModel.configs
	local pending = love.filesystem.read("userdata/update.json")
	local updated, files = self.updater:updateFilesAsync(configs.urls.update, configs.files, pending)
	if pending and not self.updater.skipped then
		love.filesystem.remove("userdata/update.json")
	end
	if updated and files and not self.updater.skipped then
		configs.files = files
		self.configModel:write()
	end
	return updated
end

---@return boolean?
function UpdateController:updateAsync()
	local updater = self.updater
	local configModel = self.configModel
	configModel:open("urls")
	configModel:open("files", true)
	configModel:open("network")
	configModel:read()
	self.settings:load()

	local configs = configModel.configs
	self.network:setProxy(configs.network.socks5)
	if
		configs.urls.update == "" or
		not self.settings:getBoolean(Settings.keys.misc.auto_update) or
		os.getenv("RIZU_DISABLE_UPDATE") == "1" or
		love.filesystem.getInfo(".git")
	then
		return
	end

	self.windowModel:load()
	local view = UpdateView(updater)
	function love.keypressed(key)
		if key == "escape" then updater:skip() end
	end
	function love.mousepressed(x, y, button)
		if button == 1 and view:overSkip(x, y) then updater:skip() end
	end
	function love.update()
		thread.update()
		self.network:update()
		self.windowModel:updateWindowState()
		delay.update()
	end
	function love.draw()
		view:draw()
	end

	thread.coro(function()
		local ok, updated = pcall(self.runAsync, self)
		if not ok then
			print(updated)
			updater.status = "Could not finish the update."
		end
		self.failed = not ok or updated == nil
		self.ready = ok and updated == true
		self.finished = true
	end)()

	delay.wait(function() return self.finished or updater.skipped end)
	love.keypressed, love.mousepressed, love.draw = nil, nil, nil
	return self.ready and not updater.skipped
end

return UpdateController
