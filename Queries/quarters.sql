-- Goal: when does each team score, and when does it get scored on?
-- Result: one row per team, with points per game scored and allowed in each quarter
--
-- The score only goes up, so a quarter's points are its highest score minus the highest one before it

WITH scores AS (
    SELECT game_id, MAX(week) AS week, home_team, away_team, MIN(qtr, 5) AS quarter,
           MAX(total_home_score) AS home, MAX(total_away_score) AS away
    FROM plays WHERE season_type = 'REG' AND qtr IS NOT NULL
    GROUP BY game_id, MIN(qtr, 5)
),
gained AS (
    SELECT *, home - LAG(home, 1, 0) OVER (PARTITION BY game_id ORDER BY quarter) AS home_points,
              away - LAG(away, 1, 0) OVER (PARTITION BY game_id ORDER BY quarter) AS away_points
    FROM scores
),
sides AS (
    SELECT home_team AS team, week, game_id, quarter, home_points AS scored, away_points AS allowed FROM gained
    UNION ALL
    SELECT away_team, week, game_id, quarter, away_points, home_points FROM gained
)

SELECT team, MAX(week) AS last_week,
       AVG(CASE quarter WHEN 1 THEN scored END) AS scored_1, AVG(CASE quarter WHEN 2 THEN scored END) AS scored_2,
       AVG(CASE quarter WHEN 3 THEN scored END) AS scored_3, AVG(CASE quarter WHEN 4 THEN scored END) AS scored_4,
       AVG(CASE quarter WHEN 1 THEN allowed END) AS allowed_1, AVG(CASE quarter WHEN 2 THEN allowed END) AS allowed_2,
       AVG(CASE quarter WHEN 3 THEN allowed END) AS allowed_3, AVG(CASE quarter WHEN 4 THEN allowed END) AS allowed_4
FROM sides GROUP BY team ORDER BY SUM(scored) DESC;
