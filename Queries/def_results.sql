-- Goal: compare last week's predicted defense points with the points they really scored
-- Result: one row per team, biggest surprise first
--
-- make_insights.py fills last_week_def first: it hides last week's scores and runs
-- def_predictions.sql, so every prediction uses only what came before that week.
-- The scoring here must match the scoring in def_predictions.sql

WITH
-- That week's plays, with a 1 for each thing that earns points
events AS (
    SELECT p.*,
           play_type IN ('kickoff', 'punt', 'field_goal', 'extra_point') AS is_kick,
           COALESCE(punt_blocked, 0) = 1
               OR COALESCE(field_goal_result, '') = 'blocked'
               OR COALESCE(extra_point_result, '') = 'blocked' AS block
    FROM plays p
    WHERE p.season_type = 'REG'
      AND p.week = (SELECT MAX(week) FROM last_week_def)
),

-- Points from what the defense did, one row per scoring play
play_points AS (
    SELECT defteam AS team,
           COALESCE(sack, 0) * 1 + COALESCE(interception, 0) * 2 + COALESCE(safety, 0) * 2
             + block * 2 + COALESCE(defensive_two_point_conv, 0) * 2 AS points
    FROM events
    UNION ALL
    -- on kicks either team can recover a fumble or score; otherwise only the defense can
    SELECT fumble_recovery_1_team, 2
    FROM events
    WHERE fumble_lost = 1
      AND fumble_recovery_1_team <> fumbled_1_team
      AND (fumble_recovery_1_team = defteam OR is_kick)
    UNION ALL
    SELECT td_team, 6
    FROM events
    WHERE touchdown = 1 AND (td_team = defteam OR is_kick)
),

-- The other team's final score
scores AS (
    SELECT season, week, home_team AS team, away_score AS allowed FROM games WHERE game_type = 'REG'
    UNION ALL
    SELECT season, week, away_team, home_score FROM games WHERE game_type = 'REG'
),
allowed_points AS (
    SELECT team, allowed,
           CASE WHEN allowed = 0 THEN 10 WHEN allowed <= 6 THEN 7 WHEN allowed <= 13 THEN 4
                WHEN allowed <= 20 THEN 1 WHEN allowed <= 27 THEN 0 WHEN allowed <= 34 THEN -1
                ELSE -4 END AS points
    FROM scores
    WHERE season = (SELECT MAX(season) FROM games)
      AND week = (SELECT MAX(week) FROM last_week_def)
)

SELECT l.team, l.week, l.team || ' ' || l.matchup AS name,
       ROUND(l.predicted_points, 1) AS predicted,
       a.points + (SELECT SUM(p.points) FROM play_points p WHERE p.team = l.team) AS actual,
       ROUND(a.points + (SELECT SUM(p.points) FROM play_points p WHERE p.team = l.team)
             - l.predicted_points, 1) AS difference
FROM last_week_def l
JOIN allowed_points a ON a.team = l.team
ORDER BY difference DESC, l.team;
