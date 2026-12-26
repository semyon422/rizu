DROP TABLE IF EXISTS chart_collections;
DROP TABLE IF EXISTS collections;

CREATE TABLE playlists (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	name TEXT NOT NULL UNIQUE
);

CREATE TABLE playlist_chartdiffs (
	playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
	chartdiff_id INTEGER NOT NULL REFERENCES chartdiffs(id) ON DELETE CASCADE,
	PRIMARY KEY (playlist_id, chartdiff_id)
) WITHOUT ROWID;

CREATE INDEX playlist_chartdiffs_diff_idx ON playlist_chartdiffs(chartdiff_id);
