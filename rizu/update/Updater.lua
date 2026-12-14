local class = require("class")
local json = require("json")

---@class rizu.update.Updater
---@operator call: rizu.update.Updater
local Updater = class()

---@param updater_io rizu.update.UpdaterIO
function Updater:new(updater_io)
	self.updater_io = updater_io
end

Updater.status = ""
Updater.total = 0
Updater.downloaded = 0
Updater.skipped = false
Updater.installing = false

function Updater:skip()
	if not self.installing then
		self.skipped = true
	end
end

---@class rizu.UpdateFile
---@field path string
---@field hash integer?
---@field hash_old integer?
---@field url string?

---@param server sphere.FilesConfig
---@param client sphere.FilesConfig
---@return rizu.UpdateFile[]
function Updater:mergeLists(server, client)
	---@type {[string]: rizu.UpdateFile}
	local map = {}
	for _, file in ipairs(server) do
		local path = file.path
		map[path] = map[path] or {}
		map[path].hash = file.hash
		map[path].url = file.url
		map[path].path = path
	end
	for _, file in ipairs(client) do
		local path = file.path
		map[path] = map[path] or {}
		map[path].hash_old = file.hash
		map[path].path = path
	end

	---@type rizu.UpdateFile[]
	local list = {}
	for _, file in pairs(map) do
		table.insert(list, file)
	end
	table.sort(list, function(a, b)
		return a.path < b.path
	end)

	return list
end

---@param server_filelist sphere.FilesConfig
---@param client_filelist sphere.FilesConfig
---@return rizu.UpdateFile[] download
---@return rizu.UpdateFile[] remove
function Updater:getActionLists(server_filelist, client_filelist)
	local filelist = self:mergeLists(server_filelist, client_filelist)

	---@type rizu.UpdateFile[]
	local download = {}
	---@type rizu.UpdateFile[]
	local remove = {}

	for _, file in ipairs(filelist) do
		if not file.hash then
			table.insert(remove, file)
		elseif not file.hash_old or file.hash ~= file.hash_old then
			local _hash = self.updater_io:crc32Async(file.path)
			if _hash ~= file.hash then
				table.insert(download, file)
			end
		end
	end

	return download, remove
end

---@param status string
function Updater:setStatus(status)
	self.status = status
	print(status)
end

---@param files sphere.FilesConfig
---@return boolean
local function validFiles(files)
	if type(files) ~= "table" or #files == 0 then return false end
	for _, file in ipairs(files) do
		if type(file) ~= "table" or type(file.hash) ~= "number" or type(file.url) ~= "string" then
			return false
		end
		local path = file.path
		if type(path) ~= "string" or path == "" or path:find("^/") or path:find("[:\\%c]")
			or ("/" .. path .. "/"):find("/../", 1, true) then
			return false
		end
	end
	return true
end

---@param update_url string
---@param client_filelist sphere.FilesConfig
---@param pending string?
---@return boolean?
---@return sphere.FilesConfig?
function Updater:updateFilesAsync(update_url, client_filelist, pending)
	local io = self.updater_io
	self:setStatus("Checking for updates...")
	local response = pending or io:downloadAsync(update_url)
	if type(response) ~= "string" then
		self:setStatus("Could not download the update file list.")
		return
	end

	local ok, files = pcall(json.decode, response)
	if not ok or not validFiles(files) then
		self:setStatus("Invalid update file list.")
		return
	end

	self:setStatus("Checking local files...")
	local download, remove = self:getActionLists(files, client_filelist)
	self.total = #download
	if #download + #remove == 0 then return false end

	for _, file in ipairs(download) do
		self:setStatus(file.path)
		local staged = "userdata/update/" .. file.path
		if not pending then
			local written, err = io:downloadAsync(file.url, staged)
			if not written then
				self:setStatus(err or ("Could not download " .. file.path))
				return
			end
		end
		if io:crc32Async(staged) ~= file.hash then
			self:setStatus("Could not verify " .. file.path)
			return
		end
		self.downloaded = self.downloaded + 1
	end

	if self.skipped then
		if not pending and not io:savePendingAsync(response) then
			self:setStatus("Could not save the pending update.")
			return
		end
		return true, files
	end

	self.installing = true
	for _, file in ipairs(download) do
		self:setStatus("Installing " .. file.path)
		if not io:installAsync("userdata/update/" .. file.path, file.path) then
			self:setStatus("Could not install " .. file.path)
			return
		end
	end
	for _, file in ipairs(remove) do
		if not io:removeAsync(file.path) then
			self:setStatus("Could not remove " .. file.path)
			return
		end
	end
	return true, files
end

return Updater
