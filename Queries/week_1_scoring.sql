-- Goal: did Week 1 show how good each offense is?
-- Result: one row per team, with its Week 1 points and its average since then

WITH sides AS (
    SELECT home_team AS team, week, home_score AS points FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, week, away_score FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
)

SELECT team, MAX(week) AS last_week, AVG(CASE WHEN week = 1 THEN points END) AS week_1, AVG(CASE WHEN week > 1 THEN points END) AS since
FROM sides GROUP BY team;
