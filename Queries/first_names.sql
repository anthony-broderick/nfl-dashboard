-- Goal: which first name scores the most touchdowns?
-- Result: the ten first names with the most touchdowns this season

SELECT substr(p.full_name, 1, instr(p.full_name, ' ') - 1) AS name,
       COUNT(DISTINCT f.player_id) || CASE WHEN COUNT(DISTINCT f.player_id) = 1 THEN ' scorer' ELSE ' scorers' END AS note,
       SUM(f.tds) AS value
FROM (SELECT player_id, rushing_tds + receiving_tds + special_teams_tds + def_tds AS tds FROM player_games) f
JOIN players p ON p.player_id = f.player_id
WHERE f.tds > 0
GROUP BY name ORDER BY value DESC LIMIT 10;
