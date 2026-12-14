local Updater = require("rizu.update.Updater")
local class = require("class")
local json = require("json")

---@class rizu.update.FakeUIO
---@operator call: rizu.update.FakeUIO
---@field downloaded {[1]: string, [2]: string}[]
---@field removed string[]
---@field hashed string[]
---@field crc32_by_path {[string]: integer}
---@field data_by_url {[string]: string}
local FakeUIO = class()

function FakeUIO:new()
	self.downloaded = {}
	self.removed = {}
	self.installed = {}
	self.hashed = {}
	self.crc32_by_path = {}
	self.data_by_url = {}
	self.staged = {a = 0, b = 1, c = 2}
end

function FakeUIO:downloadAsync(url, path)
	if not path then
		return self.data_by_url[url]
	end
	table.insert(self.downloaded, {url, path})
	return true
end

function FakeUIO:savePendingAsync(response)
	self.pending = response
	return true
end

function FakeUIO:installAsync(staged, path)
	table.insert(self.installed, path)
	return true
end

function FakeUIO:removeAsync(path)
	table.insert(self.removed, path)
	return true
end

---@param path string
function FakeUIO:crc32Async(path)
	local staged = path:match("^userdata/update/(.*)")
	if staged then
		return self.staged[staged]
	end
	table.insert(self.hashed, path)
	return self.crc32_by_path[path]
end

local test = {}

---@param t testing.T
function test.clean_download(t)
	local uio = FakeUIO()

	local server_files = {
		{path = "a", hash = 0, url = "/a"},
		{path = "b", hash = 1, url = "/b"},
	}
	uio.data_by_url["/files.json"] = json.encode(server_files)

	local updater = Updater(uio)
	local ok, files = updater:updateFilesAsync("/files.json", {})

	t:eq(ok, true)
	t:tdeq(files, server_files)
	t:tdeq(uio.downloaded, {
		{"/a", "userdata/update/a"},
		{"/b", "userdata/update/b"},
	})
	t:eq(#uio.removed, 0)
	t:tdeq(uio.hashed, {
		"a",
		"b",
	})
end

---@param t testing.T
function test.no_update(t)
	local uio = FakeUIO()

	local server_files = {
		{path = "a", hash = 0, url = "/a"},
		{path = "b", hash = 1, url = "/a"},
	}
	uio.data_by_url["/files.json"] = json.encode(server_files)
	uio.crc32_by_path = {
		a = 0,
		b = 1,
	}

	local updater = Updater(uio)
	local ok, files = updater:updateFilesAsync("/files.json", {
		{path = "a", hash = 0},
		{path = "b", hash = 1},
	})

	t:assert(not ok)
	t:eq(#uio.downloaded, 0)
	t:eq(#uio.removed, 0)
	t:eq(#uio.hashed, 0)
end

---@param t testing.T
function test.add_remove_keep(t)
	local uio = FakeUIO()

	local server_files = {
		{path = "b", hash = 1, url = "/b"},
		{path = "c", hash = 2, url = "/c"},
	}
	uio.data_by_url["/files.json"] = json.encode(server_files)
	uio.crc32_by_path = {
		a = 0,
		b = 1,
	}

	local updater = Updater(uio)
	local ok, files = updater:updateFilesAsync("/files.json", {
		{path = "a", hash = 0, url = "/a"},
		{path = "b", hash = 1, url = "/b"},
	})

	t:tdeq(uio.downloaded, {
		{"/c", "userdata/update/c"},
	})
	t:tdeq(uio.removed, {
		"a",
	})
	t:tdeq(uio.hashed, {
		"c",
	})
end

---@param t testing.T
function test.empty_local_list(t)
	local uio = FakeUIO()

	local server_files = {
		{path = "b", hash = 1, url = "/b"},
		{path = "c", hash = 2, url = "/c"},
	}
	uio.data_by_url["/files.json"] = json.encode(server_files)
	uio.crc32_by_path = {
		a = 0,
		b = 1,
	}

	local updater = Updater(uio)
	local ok, files = updater:updateFilesAsync("/files.json", {})

	t:tdeq(uio.downloaded, {
		{"/c", "userdata/update/c"},
	})
	t:eq(#uio.removed, 0)
	t:tdeq(uio.hashed, {
		"b",
		"c",
	})
end

---@param t testing.T
function test.empty_local_list_wrong_hash(t)
	local uio = FakeUIO()

	local server_files = {
		{path = "b", hash = 1, url = "/b"},
		{path = "c", hash = 2, url = "/c"},
	}
	uio.data_by_url["/files.json"] = json.encode(server_files)
	uio.crc32_by_path = {
		b = 2, -- <--
	}

	local updater = Updater(uio)
	local ok, files = updater:updateFilesAsync("/files.json", {})

	t:tdeq(uio.downloaded, {
		{"/b", "userdata/update/b"},
		{"/c", "userdata/update/c"},
	})
	t:eq(#uio.removed, 0)
	t:tdeq(uio.hashed, {
		"b",
		"c",
	})
end

---@param t testing.T
function test.skip_during_download_installs_offline_after_restart(t)
	local io = FakeUIO()
	local client = {{path = "old", hash = 1}}
	io.data_by_url["/files.json"] = json.encode({
		{path = "a", hash = 0, url = "/a"},
		{path = "b", hash = 1, url = "/b"},
	})
	local updater = Updater(io)
	function io:downloadAsync(url, path)
		if path == "userdata/update/b" then
			t:eq(updater.downloaded, 1)
			t:eq(updater.total, 2)
			t:eq(updater.status, "b")
			updater:skip()
		end
		return FakeUIO.downloadAsync(self, url, path)
	end
	t:eq(updater:updateFilesAsync("/files.json", client), true)
	t:eq(updater.downloaded, 2)
	t:eq(#io.installed, 0)
	t:eq(#io.removed, 0)
	t:eq(io.pending, io.data_by_url["/files.json"])

	io.data_by_url = {}
	t:eq(Updater(io):updateFilesAsync("/files.json", client, io.pending), true)
	t:eq(#io.downloaded, 2)
	t:tdeq(io.installed, {"a", "b"})
	t:tdeq(io.removed, {"old"})
end

---@param t testing.T
function test.failed_verification_never_marks_ready(t)
	local io = FakeUIO()
	io.data_by_url["/files.json"] = json.encode({{path = "a", hash = 1, url = "/a"}})
	local updater = Updater(io)
	updater:skip()
	local updated = updater:updateFilesAsync("/files.json", {})
	t:eq(updated, nil)
	t:eq(io.pending, nil)
	t:eq(updater.downloaded, 0)
end

---@param t testing.T
function test.invalid_manifest_never_changes_files(t)
	local io = FakeUIO()
	for _, manifest in ipairs({"{}", "[]", '[{"path":"../a","url":"/a","hash":1}]'}) do
		io.data_by_url["/files.json"] = manifest
		local updated = Updater(io):updateFilesAsync("/files.json", {{path = "old", hash = 1}})
		t:eq(updated, nil)
	end
	t:eq(#io.removed, 0)
	t:eq(#io.downloaded, 0)
end

return test
