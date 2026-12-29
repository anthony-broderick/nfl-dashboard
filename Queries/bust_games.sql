-- Goal: who fell far short of our prediction the most often?
-- Result: the ten names per position with the most bust games, most first
--
-- A bust is a game with at most half the points we predicted, and at least 5 fewer points.
-- Needs the all_results table, which make_insights.py makes from the results queries

WITH counts AS (
    SELECT position, player_id, name, team, MAX(week) AS last_week, COUNT(*) AS games,
           SUM(actual <= predicted * 0.5 AND actual <= predicted - 5) AS busts,
           AVG(actual) AS average
    FROM all_results
    GROUP BY position, player_id
),
ranked AS (
    SELECT c.*, ROW_NUMBER() OVER (PARTITION BY position ORDER BY busts DESC, average DESC) AS place
    FROM counts c WHERE busts > 0
)

SELECT position, team, name, busts || ' of ' || games || ' games' AS note, busts AS value,
       (SELECT MAX(week) FROM all_results) AS last_week
FROM ranked
WHERE place <= 10
ORDER BY position, place;
