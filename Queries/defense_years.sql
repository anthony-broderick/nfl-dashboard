-- Goal: do good defenses stay good?
-- Result: one row per team, with points allowed per game last season and this one

WITH sides AS (
    SELECT season, week, home_team AS team, away_score AS allowed FROM games WHERE game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT season, week, away_team, home_score FROM games WHERE game_type = 'REG' AND home_score IS NOT NULL
),
last AS (SELECT MAX(season) AS season FROM sides)

SELECT team, (SELECT season FROM last) AS season,
       AVG(CASE WHEN season = (SELECT season FROM last) - 1 THEN allowed END) AS before,
       AVG(CASE WHEN season = (SELECT season FROM last) THEN allowed END) AS now,
       MAX(CASE WHEN season = (SELECT season FROM last) THEN week END) AS last_week
FROM sides WHERE season >= (SELECT season FROM last) - 1 GROUP BY team;
