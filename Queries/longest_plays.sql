-- Goal: what were the longest plays this season?
-- Result: the ten longest runs and catches, longest first

SELECT p.posteam AS team,
       substr(r.full_name, 1, 1) || '.' || r.last_name AS name,
       CASE WHEN p.play_type = 'pass' THEN 'Pass' ELSE 'Run' END
         || CASE WHEN p.touchdown = 1 AND p.td_team = p.posteam THEN ' for a TD' ELSE '' END
         || ' vs. ' || p.defteam || ', Week ' || p.week AS note,
       p.yards_gained AS value
FROM plays p
JOIN players r ON r.player_id = CASE WHEN p.play_type = 'pass' THEN p.receiver_player_id ELSE p.rusher_player_id END
WHERE p.season_type = 'REG' AND p.play_type IN ('run', 'pass')
ORDER BY p.yards_gained DESC, p.week, p.game_id
LIMIT 10;
