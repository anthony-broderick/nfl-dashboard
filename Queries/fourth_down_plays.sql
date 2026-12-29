-- Goal: what were the longest 4th downs anyone got?
-- Result: the ten conversions this season that needed the most yards

SELECT p.posteam AS team, substr(r.full_name, 1, 1) || '.' || r.last_name AS name,
       CASE WHEN p.play_type = 'pass' THEN 'Pass' ELSE 'Run' END || ' for ' || p.yards_gained || ' vs. ' || p.defteam || ', Week ' || p.week AS note,
       p.ydstogo AS value, (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM plays p JOIN players r ON r.player_id = CASE WHEN p.play_type = 'pass' THEN p.receiver_player_id ELSE p.rusher_player_id END
WHERE p.season_type = 'REG' AND p.down = 4 AND p.play_type IN ('run', 'pass') AND p.yards_gained >= p.ydstogo
ORDER BY p.ydstogo DESC, p.yards_gained DESC LIMIT 10;
