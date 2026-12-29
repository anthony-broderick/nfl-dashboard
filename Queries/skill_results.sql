-- Goal: compare each week's predicted points for running backs, receivers and tight ends with the real ones
-- Result: one row per player we predicted who played that week, newest week and biggest surprise first.
-- place = his rank at his position in our predictions that week
--
-- make_insights.py fills past_skill_predictions first: for each week it hides that week's
-- scores and runs skill_predictions.sql, so it uses only what came before.
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH ranked AS (
    SELECT p.*, ROW_NUMBER() OVER (PARTITION BY week, position ORDER BY predicted_points DESC, player_id) AS place
    FROM past_skill_predictions p
)

SELECT LOWER(r.position) AS position, r.team, r.week, r.player AS name, r.player_id, r.place,
       ROUND(r.predicted_points, 1) AS predicted,
       f.points AS actual,
       ROUND(f.points - r.predicted_points, 1) AS difference
FROM ranked r
JOIN fantasy f ON f.player_id = r.player_id AND f.week = r.week
ORDER BY r.week DESC, difference DESC, r.team;
