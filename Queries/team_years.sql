-- Goal: which teams are better than last season?
-- Result: one row per team, with its average point margin last season and this one

WITH sides AS (
    SELECT season, week, home_team AS team, home_score - away_score AS margin FROM games WHERE game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT season, week, away_team, away_score - home_score FROM games WHERE game_type = 'REG' AND home_score IS NOT NULL
),
last AS (SELECT MAX(season) AS season FROM sides)

SELECT team, l.season, MAX(CASE WHEN s.season = l.season THEN week END) AS last_week,
       AVG(CASE WHEN s.season < l.season THEN margin END) AS before, AVG(CASE WHEN s.season = l.season THEN margin END) AS now
FROM sides s JOIN last l ON s.season >= l.season - 1 GROUP BY team;
