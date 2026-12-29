-- Goal: how often does a field goal go in from each distance?
-- Result: one row per distance, for the whole league over the last few seasons

SELECT CASE WHEN kick_distance < 30 THEN 'Under 30' WHEN kick_distance < 35 THEN '30 to 34' WHEN kick_distance < 40 THEN '35 to 39'
            WHEN kick_distance < 45 THEN '40 to 44' WHEN kick_distance < 50 THEN '45 to 49' WHEN kick_distance < 55 THEN '50 to 54'
            WHEN kick_distance < 60 THEN '55 to 59' ELSE '60 or longer' END AS name,
       COUNT(*) || ' tries' AS note, AVG(field_goal_result = 'made') AS value,
       (SELECT MIN(season) FROM kicks) AS first_season
FROM kicks WHERE field_goal_result IS NOT NULL
GROUP BY name ORDER BY MIN(kick_distance);
