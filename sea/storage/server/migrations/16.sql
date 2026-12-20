ALTER TABLE leaderboard_users ADD COLUMN rating_speed REAL;
ALTER TABLE leaderboard_users ADD COLUMN rating_stamina REAL;
ALTER TABLE leaderboard_users ADD COLUMN rating_jacks REAL;
ALTER TABLE leaderboard_users ADD COLUMN rating_technical REAL;

CREATE INDEX leaderboard_users_speed_idx ON leaderboard_users (leaderboard_id, rating_speed DESC, user_id) WHERE rating_speed > 0;
CREATE INDEX leaderboard_users_stamina_idx ON leaderboard_users (leaderboard_id, rating_stamina DESC, user_id) WHERE rating_stamina > 0;
CREATE INDEX leaderboard_users_jacks_idx ON leaderboard_users (leaderboard_id, rating_jacks DESC, user_id) WHERE rating_jacks > 0;
CREATE INDEX leaderboard_users_technical_idx ON leaderboard_users (leaderboard_id, rating_technical DESC, user_id) WHERE rating_technical > 0;
