-- Rizu Difficulty play ratings: the chart difficulty times the osu!mania V2 accuracy multiplier.

ALTER TABLE chartplays ADD COLUMN rating_rizu REAL NOT NULL DEFAULT 0;
ALTER TABLE chartplays ADD COLUMN rating_speed REAL NOT NULL DEFAULT 0;
ALTER TABLE chartplays ADD COLUMN rating_stamina REAL NOT NULL DEFAULT 0;
ALTER TABLE chartplays ADD COLUMN rating_jacks REAL NOT NULL DEFAULT 0;
ALTER TABLE chartplays ADD COLUMN rating_technical REAL NOT NULL DEFAULT 0;
