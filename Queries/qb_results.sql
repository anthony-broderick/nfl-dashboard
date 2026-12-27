-- Goal: compare each week's predicted quarterback points with the points they really scored
-- Result: one row per starting quarterback per finished week, newest week and biggest surprise first
--
-- make_insights.py fills past_qb_predictions first: for each week it hides that week's
-- scores and runs qb_predictions.sql, so it uses only what came before.
-- The scoring here must match the scoring in qb_predictions.sql

WITH actual AS (
    SELECT week, player_id,
           ROUND(passing_yards * 0.04 + passing_tds * 4 - passing_interceptions * 1
                 + rushing_yards * 0.1 + rushing_tds * 6
                 + (passing_2pt_conversions + rushing_2pt_conversions) * 2
                 - (rushing_fumbles_lost + sack_fumbles_lost) * 2, 1) AS points
    FROM qb_games
    WHERE season = (SELECT MAX(season) FROM games)
)

SELECT l.team, l.week, l.qb AS name,
       ROUND(l.predicted_points, 1) AS predicted,
       a.points AS actual,
       ROUND(a.points - l.predicted_points, 1) AS difference
FROM past_qb_predictions l
JOIN actual a ON a.week = l.week AND a.player_id = l.qb_id
ORDER BY l.week DESC, difference DESC, l.team;
