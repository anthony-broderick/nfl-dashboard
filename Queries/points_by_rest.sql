-- Goal: do short weeks slow offenses down?
-- Result: one row per amount of rest, with the points a team scores in its regular season games since 1999. Leaves out Week 1

WITH sides AS (
    SELECT home_rest AS rest, home_score AS points FROM game_history WHERE game_type = 'REG' AND week > 1
    UNION ALL
    SELECT away_rest, away_score FROM game_history WHERE game_type = 'REG' AND week > 1
)

SELECT CASE WHEN rest <= 5 THEN 'Short week' WHEN rest <= 8 THEN 'Normal week' WHEN rest <= 12 THEN 'Extra days' ELSE 'After a bye' END AS name,
       CASE WHEN rest <= 5 THEN '4 or 5 days' WHEN rest <= 8 THEN '6 to 8 days' WHEN rest <= 12 THEN '9 to 12 days' ELSE '13 days or more' END AS note,
       AVG(points) AS value
FROM sides WHERE points IS NOT NULL
GROUP BY name ORDER BY MIN(rest);
