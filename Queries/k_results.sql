-- Goal: compare last week's predicted kicker points with the points they really scored
-- Result: one row per kicker, biggest surprise first
--
-- make_insights.py fills last_week_k first: it hides last week's scores and runs
-- k_predictions.sql, so every prediction uses only what came before that week.
-- The scoring here must match the scoring in k_predictions.sql

WITH kick_points AS (
    SELECT posteam AS team, kicker_player_name AS kicker,
           CASE WHEN extra_point_result = 'good' THEN 1
                WHEN field_goal_result = 'made' AND kick_distance >= 50 THEN 5
                WHEN field_goal_result = 'made' AND kick_distance >= 40 THEN 4
                WHEN field_goal_result = 'made' THEN 3
                ELSE 0 END AS points
    FROM kicks
    WHERE season = (SELECT MAX(season) FROM games)
      AND week = (SELECT MAX(week) FROM last_week_k)
),
actual AS (
    SELECT team, kicker, SUM(points) AS points
    FROM kick_points
    GROUP BY team, kicker
)

SELECT l.team, l.week, l.kicker AS name,
       ROUND(l.predicted_points, 1) AS predicted,
       COALESCE(a.points, 0) AS actual,
       ROUND(COALESCE(a.points, 0) - l.predicted_points, 1) AS difference
FROM last_week_k l
LEFT JOIN actual a ON a.team = l.team AND a.kicker = l.kicker
-- leave a team out if somebody else kicked for it: its predicted kicker didn't play
WHERE a.kicker IS NOT NULL
   OR l.team NOT IN (SELECT team FROM actual)
ORDER BY difference DESC, l.team;
