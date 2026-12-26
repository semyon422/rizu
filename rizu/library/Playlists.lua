local class = require("class")

---@class rizu.library.Playlist
---@field id integer
---@field name string
---@field count integer

---@class rizu.library.Playlists
---@operator call: rizu.library.Playlists
local Playlists = class()

---@param db rdb.LjsqliteDatabase
function Playlists:new(db)
	self.db = db
end

---@return rizu.library.Playlist[]
function Playlists:list()
	---@type rizu.library.Playlist[]
	local items = {}
	for _, row in ipairs(self.db:query([[
		SELECT p.id, p.name, COUNT(m.chartdiff_id) AS count FROM playlists p
		LEFT JOIN playlist_chartdiffs m ON m.playlist_id = p.id
		GROUP BY p.id ORDER BY p.name
	]])) do
		table.insert(items, {id = tonumber(row.id), name = row.name, count = tonumber(row.count)})
	end
	return items
end

---@param name string
---@return integer? id
---@return string? err
function Playlists:create(name)
	if not name:find("%S") then return nil, "Playlist name is empty" end
	local row = self.db:query([[
		INSERT INTO playlists(name) VALUES (?) ON CONFLICT(name) DO NOTHING RETURNING id
	]], {name})[1]
	if not row then return nil, "Playlist already exists" end
	return tonumber(row.id)
end

---@param id integer
---@return boolean ok
---@return string? err
function Playlists:remove(id)
	if not self.db:query("DELETE FROM playlists WHERE id = ? RETURNING id", {id})[1] then
		return false, "Playlist not found"
	end
	return true
end

---@param id integer
---@param chartdiff_id integer
---@return boolean ok
---@return string? err
function Playlists:addChartdiff(id, chartdiff_id)
	local row = self.db:query([[
		INSERT INTO playlist_chartdiffs(playlist_id, chartdiff_id)
		SELECT p.id, d.id FROM playlists p, chartdiffs d WHERE p.id = ? AND d.id = ?
		ON CONFLICT DO NOTHING RETURNING 1
	]], {id, chartdiff_id})[1]
	if not row then return false, "Missing playlist, missing chart difficulty or duplicate entry" end
	return true
end

---@param id integer
---@param chartdiff_id integer
---@return boolean ok
---@return string? err
function Playlists:removeChartdiff(id, chartdiff_id)
	local row = self.db:query([[
		DELETE FROM playlist_chartdiffs WHERE playlist_id = ? AND chartdiff_id = ? RETURNING 1
	]], {id, chartdiff_id})[1]
	if not row then return false, "Chart difficulty not in playlist" end
	return true
end

return Playlists
