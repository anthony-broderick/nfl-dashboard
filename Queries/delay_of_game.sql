-- Goal: in which stadiums do teams run out of time the most?
-- Result: one row per stadium with its delay of game penalties per game this season, both teams together, most first
--
-- Declined penalties don't count, and games at neutral stadiums are left out. If two teams share a stadium, the second one is in also

WITH penalties AS (
    SELECT game_id, COUNT(*) AS penalties FROM plays
    WHERE season_type = 'REG' AND penalty = 1 AND penalty_type LIKE '%Delay of Game' GROUP BY game_id
)

SELECT h.stadium AS name, MIN(h.home_team) AS team, CASE WHEN MIN(h.home_team) <> MAX(h.home_team) THEN MAX(h.home_team) END AS also,
       COUNT(*) AS games, COALESCE(SUM(p.penalties), 0) AS penalties,
       COALESCE(SUM(p.penalties), 0) * 1.0 / COUNT(*) AS value, MAX(MAX(h.week)) OVER () AS last_week
FROM game_history h LEFT JOIN penalties p ON p.game_id = h.game_id
WHERE h.season = (SELECT MAX(season) FROM plays) AND h.game_type = 'REG' AND h.location = 'Home' AND h.home_score IS NOT NULL
GROUP BY h.stadium ORDER BY value DESC, penalties DESC, name;
