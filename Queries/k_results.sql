-- Goal: compare each week's predicted kicker points with the points they really scored
-- Result: one row per kicker per finished week, newest week and biggest surprise first
--
-- make_insights.py fills past_k_predictions first: for each week it hides that week's
-- scores and runs k_predictions.sql, so it uses only what came before.
-- The scoring here must match the scoring in k_predictions.sql

WITH kick_points AS (
    SELECT week, posteam AS team, kicker_player_name AS kicker,
           CASE WHEN extra_point_result = 'good' THEN 1
                WHEN field_goal_result = 'made' AND kick_distance >= 50 THEN 5
                WHEN field_goal_result = 'made' AND kick_distance >= 40 THEN 4
                WHEN field_goal_result = 'made' THEN 3
                ELSE 0 END AS points
    FROM kicks
    WHERE season = (SELECT MAX(season) FROM games)
),
actual AS (
    SELECT week, team, kicker, SUM(points) AS points
    FROM kick_points
    GROUP BY week, team, kicker
)

SELECT l.team, l.week, l.kicker AS name,
       ROUND(l.predicted_points, 1) AS predicted,
       COALESCE(a.points, 0) AS actual,
       ROUND(COALESCE(a.points, 0) - l.predicted_points, 1) AS difference
FROM past_k_predictions l
LEFT JOIN actual a ON a.week = l.week AND a.team = l.team AND a.kicker = l.kicker
-- leave a team out if somebody else kicked for it: its predicted kicker didn't play
WHERE a.kicker IS NOT NULL
   OR NOT EXISTS (SELECT 1 FROM actual x WHERE x.week = l.week AND x.team = l.team)
ORDER BY l.week DESC, difference DESC, l.team;
