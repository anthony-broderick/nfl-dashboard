-- Goal: which rookie defenders make the big plays?
-- Result: the 14 rookies with the most sacks and interceptions together

SELECT substr(p.full_name, 1, 1) || '.' || p.last_name AS player, p.team, SUM(g.def_sacks) AS sacks,
       SUM(g.def_interceptions) AS interceptions, (SELECT MAX(week) FROM player_games) AS last_week
FROM player_games g JOIN players p ON p.player_id = g.player_id
WHERE p.rookie = 1 AND p.position IN ('DL', 'LB', 'DB')
GROUP BY p.player_id HAVING SUM(g.def_sacks) + SUM(g.def_interceptions) > 0
ORDER BY SUM(g.def_sacks) + SUM(g.def_interceptions) DESC, SUM(g.def_tackles_solo) DESC LIMIT 14;
