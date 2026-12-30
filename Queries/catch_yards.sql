-- Goal: what are the most receiving yards in a game with 1 catch, 2 catches, 3 catches and so on?
-- Result: one row per number of catches someone had in a game this season. If players tie, the first one to do it, with the others in tied

WITH ranked AS (
    SELECT g.receptions, g.receiving_yards AS value, p.full_name AS name, p.last_name, g.team, g.opponent_team AS opponent, g.week,
           RANK() OVER (PARTITION BY g.receptions ORDER BY g.receiving_yards DESC) AS place,
           ROW_NUMBER() OVER (PARTITION BY g.receptions ORDER BY g.receiving_yards DESC, g.week, p.full_name) AS pick
    FROM player_games g JOIN players p ON p.player_id = g.player_id
    WHERE g.receptions > 0
)

SELECT r.receptions, r.name, r.team, r.value, r.opponent, r.week,
       (SELECT GROUP_CONCAT(last_name, ', ') FROM ranked t WHERE t.receptions = r.receptions AND t.place = 1 AND t.pick > 1) AS tied,
       (SELECT MAX(week) FROM player_games) AS last_week
FROM ranked r WHERE r.pick = 1 ORDER BY r.receptions;
