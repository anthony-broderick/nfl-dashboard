-- Goal: which running backs get the ball the most, and which ones do the most with it?
-- Result: one row for each of the 32 running backs with the most carries

WITH carries AS (
    SELECT r.rusher_player_id AS player_id,
           r.posteam AS team,            -- SQLite takes this from the MAX(week) row
           MAX(r.week) AS last_week,
           COUNT(*) AS carries,
           COUNT(DISTINCT r.game_id) AS games,
           AVG(r.epa) AS epa
    FROM plays r
    WHERE r.season_type = 'REG' AND r.play_type = 'run' AND r.rusher_player_id IS NOT NULL AND r.epa IS NOT NULL
    GROUP BY r.rusher_player_id
)

SELECT substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
       c.team,
       (SELECT MAX(last_week) FROM carries) AS last_week,
       c.carries,
       ROUND(c.carries * 1.0 / c.games, 4) AS carries_per_game,
       ROUND(c.epa, 4) AS epa_per_carry
FROM carries c
JOIN players p ON p.player_id = c.player_id
WHERE p.position = 'RB'
ORDER BY c.carries DESC
LIMIT 32;
