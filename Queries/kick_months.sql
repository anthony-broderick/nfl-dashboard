-- Goal: do kickers get worse when it gets cold?
-- Result: one row per month, with field goals made from 40 yards and farther over the last few seasons

SELECT CASE substr(g.gameday, 6, 2) WHEN '09' THEN 'September' WHEN '10' THEN 'October' WHEN '11' THEN 'November'
            WHEN '12' THEN 'December' ELSE 'January' END AS name,
       COUNT(*) || ' tries' AS note, AVG(k.field_goal_result = 'made') AS value, (SELECT MIN(season) FROM kicks) AS first_season
FROM kicks k JOIN games g ON g.game_id = k.game_id
WHERE k.field_goal_result IS NOT NULL AND k.kick_distance >= 40
GROUP BY name ORDER BY MIN(CASE WHEN substr(g.gameday, 6, 2) < '08' THEN 13 ELSE CAST(substr(g.gameday, 6, 2) AS INTEGER) END);
