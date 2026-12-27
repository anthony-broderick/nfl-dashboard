-- Goal: where on the field does each defense give up passing yards?
-- Result: one row per team, the one that allows the most yards per pass first

WITH throws AS (
    SELECT defteam, week, pass_location, air_yards, COALESCE(passing_yards, 0) AS yards
    FROM plays
    WHERE season_type = 'REG'
      AND pass_location IS NOT NULL      -- leaves out sacks and most passes thrown away
      AND air_yards IS NOT NULL
      AND down IS NOT NULL               -- leaves out two-point tries
)

SELECT defteam AS team,
       MAX(week) AS last_week,
       ROUND(AVG(yards), 2) AS all_passes,
       ROUND(AVG(CASE WHEN air_yards < 0 THEN yards END), 2) AS behind_line,
       ROUND(AVG(CASE WHEN air_yards BETWEEN 0 AND 9 THEN yards END), 2) AS short,
       ROUND(AVG(CASE WHEN air_yards BETWEEN 10 AND 19 THEN yards END), 2) AS medium,
       ROUND(AVG(CASE WHEN air_yards >= 20 THEN yards END), 2) AS deep,
       ROUND(AVG(CASE WHEN pass_location = 'left' THEN yards END), 2) AS left_side,
       ROUND(AVG(CASE WHEN pass_location = 'middle' THEN yards END), 2) AS middle,
       ROUND(AVG(CASE WHEN pass_location = 'right' THEN yards END), 2) AS right_side
FROM throws
GROUP BY defteam
ORDER BY all_passes DESC, team;
