-- Goal: compare each week's predicted defense points with the points they really scored
-- Result: one row per team per finished week, newest week and biggest surprise first
--
-- make_insights.py fills past_def_predictions first: for each week it hides that week's
-- scores and runs def_predictions.sql, so it uses only what came before.
-- The scoring here must match the scoring in def_predictions.sql

WITH
-- This season's plays, with a 1 for each thing that earns points
events AS (
    SELECT p.*,
           play_type IN ('kickoff', 'punt', 'field_goal', 'extra_point') AS is_kick,
           COALESCE(punt_blocked, 0) = 1
               OR COALESCE(field_goal_result, '') = 'blocked'
               OR COALESCE(extra_point_result, '') = 'blocked' AS block
    FROM plays p
    WHERE p.season_type = 'REG'
),

-- Points from what the defense did, one row per scoring play
play_points AS (
    SELECT week, defteam AS team,
           COALESCE(sack, 0) * 1 + COALESCE(interception, 0) * 2 + COALESCE(safety, 0) * 2
             + block * 2 + COALESCE(defensive_two_point_conv, 0) * 2 AS points
    FROM events
    UNION ALL
    -- on kicks either team can recover a fumble or score; otherwise only the defense can
    SELECT week, fumble_recovery_1_team, 2
    FROM events
    WHERE fumble_lost = 1
      AND fumble_recovery_1_team <> fumbled_1_team
      AND (fumble_recovery_1_team = defteam OR is_kick)
    UNION ALL
    SELECT week, td_team, 6
    FROM events
    WHERE touchdown = 1 AND (td_team = defteam OR is_kick)
),
team_points AS (
    SELECT week, team, SUM(points) AS points FROM play_points GROUP BY week, team
),

-- The other team's final score
scores AS (
    SELECT season, week, home_team AS team, away_score AS allowed FROM games WHERE game_type = 'REG'
    UNION ALL
    SELECT season, week, away_team, home_score FROM games WHERE game_type = 'REG'
),
allowed_points AS (
    SELECT week, team,
           CASE WHEN allowed = 0 THEN 10 WHEN allowed <= 6 THEN 7 WHEN allowed <= 13 THEN 4
                WHEN allowed <= 20 THEN 1 WHEN allowed <= 27 THEN 0 WHEN allowed <= 34 THEN -1
                ELSE -4 END AS points
    FROM scores
    WHERE season = (SELECT MAX(season) FROM games)
)

SELECT l.team, l.week, l.team || ' ' || l.matchup AS name,
       ROUND(l.predicted_points, 1) AS predicted,
       a.points + t.points AS actual,
       ROUND(a.points + t.points - l.predicted_points, 1) AS difference
FROM past_def_predictions l
JOIN allowed_points a ON a.week = l.week AND a.team = l.team
JOIN team_points t ON t.week = l.week AND t.team = l.team
ORDER BY l.week DESC, difference DESC, l.team;
