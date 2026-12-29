-- Goal: do tall players catch more touchdowns?
-- Result: the 30 players with the most touchdown catches, with their height in inches

SELECT substr(p.full_name, 1, 1) || '.' || p.last_name AS player, p.team, p.height,
       SUM(g.receiving_tds) AS tds, (SELECT MAX(week) FROM player_games) AS last_week
FROM player_games g JOIN players p ON p.player_id = g.player_id
WHERE p.height IS NOT NULL AND p.position IN ('WR', 'TE', 'RB')
GROUP BY g.player_id
ORDER BY tds DESC, SUM(g.receiving_yards) DESC
LIMIT 30;
