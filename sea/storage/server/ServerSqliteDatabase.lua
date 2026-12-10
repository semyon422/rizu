local class = require("class")
local io_util = require("io_util")
local TableOrm = require("rdb.TableOrm")
local Models = require("rdb.Models")
local SqliteMigrator = require("rdb.db.SqliteMigrator")
local autoload = require("autoload")
local io_util = require("io_util")

---@class sea.ServerSqliteDatabase
---@operator call: sea.ServerSqliteDatabase
local ServerSqliteDatabase = class()

ServerSqliteDatabase.path = "server-state/server.db"

local user_version = 15

---@param db rdb.SqliteDatabase
function ServerSqliteDatabase:new(db)
	self.db = db
	self.orm = TableOrm(db)
	self.models = Models(autoload("sea.storage.server.models", true), self.orm)
	self.migrator = SqliteMigrator(db)

	self.migrations = setmetatable({}, {__index = function(_, k)
		return io_util.read_file(("sea/storage/server/migrations/%s.sql"):format(k))
	end})

	-- Databases created from a db.sql that predated these columns are already past
	-- version 13, so migration 13 never adds them there. Add whichever are missing.
	---@param db rdb.SqliteDatabase
	self.migrations[15] = function(db)
		local columns = {}
		for _, column in ipairs(db:columns("chartdiffs")) do
			columns[column] = true
		end
		for _, column in ipairs({
			"skillset INTEGER",
			"pattern_1 INTEGER",
			"pattern_2 INTEGER",
			"pattern_share_1 REAL",
			"pattern_share_2 REAL",
			"pattern_bpm_1 REAL",
			"pattern_bpm_2 REAL",
		}) do
			if not columns[column:match("^(%S+)")] then
				db:exec("ALTER TABLE chartdiffs ADD COLUMN " .. column)
			end
		end
	end
end

function ServerSqliteDatabase:remove()
	os.remove(self.path)
end

function ServerSqliteDatabase:open()
	local db = self.db
	db:open(self.path)
	db:exec("PRAGMA journal_mode = WAL")
	db:exec("PRAGMA synchronous = NORMAL")
	db:exec("PRAGMA busy_timeout = 10000")
	db:exec("PRAGMA foreign_keys = ON")

	local ver = db:user_version()

	if ver == 0 then
		db:exec(io_util.read_file("sea/storage/server/db.sql"))
		db:exec(io_util.read_file("sea/storage/shared/db.sql"))
		db:exec(dofile("sea/storage/server/db.lua"))
		db:user_version(user_version)
		ver = user_version
	else
		self:migrate()
	end
end

function ServerSqliteDatabase:close()
	self.db:close()
end

function ServerSqliteDatabase:migrate()
	self.migrator:migrate(user_version, self.migrations)
end

return ServerSqliteDatabase
