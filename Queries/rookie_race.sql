-- Goal: how have the best rookies' seasons added up, week by week?
-- Result: one row per week for the four rookies with the most yards at each position, with their yards so far

WITH totals AS (
    SELECT position, player_id, ROW_NUMBER() OVER (PARTITION BY position ORDER BY SUM(yards) DESC, player_id) AS place
    FROM fantasy WHERE rookie = 1 AND position <> 'K' GROUP BY player_id
),
weeks AS (SELECT DISTINCT week FROM fantasy)

SELECT t.position, t.place, (SELECT player FROM fantasy WHERE player_id = t.player_id) AS player,
       (SELECT team FROM fantasy WHERE player_id = t.player_id) AS team, w.week,
       COALESCE((SELECT SUM(yards) FROM fantasy f WHERE f.player_id = t.player_id AND f.week <= w.week), 0) AS yards
FROM totals t CROSS JOIN weeks w
WHERE t.place <= 4 ORDER BY t.position, t.place, w.week;
