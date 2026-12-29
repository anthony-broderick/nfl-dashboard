-- Goal: which quarterbacks help with their legs?
-- Result: one row per quarterback who plays most weeks, with rushing yards and touchdowns

SELECT substr(p.full_name, 1, 1) || '.' || p.last_name AS player, p.team, SUM(g.rushing_yards) AS yards, SUM(g.rushing_tds) AS tds,
       (SELECT MAX(week) FROM player_games) AS last_week
FROM player_games g JOIN players p ON p.player_id = g.player_id
WHERE p.position = 'QB'
GROUP BY p.player_id
HAVING SUM(g.passing_yards <> 0) * 2 >= (SELECT MAX(week) FROM player_games);
