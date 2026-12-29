-- Goal: whose schedule was hard, and whose is hard from here?
-- Result: one row per team, with its opponents' average point difference per game so far and in the games left

WITH sides AS (
    SELECT home_team AS team, away_team AS opponent, week, home_score - away_score AS margin
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG'
    UNION ALL
    SELECT away_team, home_team, week, away_score - home_score
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG'
),
strength AS (SELECT team, AVG(margin) AS margin FROM sides GROUP BY team)

SELECT s.team, (SELECT MAX(week) FROM sides WHERE margin IS NOT NULL) AS last_week,
       AVG(CASE WHEN s.margin IS NOT NULL THEN o.margin END) AS played,
       AVG(CASE WHEN s.margin IS NULL THEN o.margin END) AS left_to_play
FROM sides s JOIN strength o ON o.team = s.opponent
GROUP BY s.team;
