-- Goal: which teams get touchdowns from their linemen and defenders?
-- Result: the ten teams with the most this season, with how many players scored them

WITH scorers AS (
    SELECT t.td_team AS team, substr(p.full_name, 1, 1) || '.' || p.last_name AS player, COUNT(*) AS touchdowns
    FROM plays t JOIN players p ON p.player_id = t.td_player_id
    WHERE t.season_type = 'REG' AND t.touchdown = 1 AND p.position IN ('OL', 'DL', 'LB', 'DB')
    GROUP BY t.td_team, t.td_player_id
)

SELECT team, team AS name, COUNT(*) || CASE WHEN COUNT(*) = 1 THEN ' scorer' ELSE ' scorers' END AS note,
       SUM(touchdowns) AS value
FROM scorers
GROUP BY team
ORDER BY value DESC, COUNT(*) DESC, team
LIMIT 10;
