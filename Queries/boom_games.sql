-- Goal: who beat our prediction by a lot the most often?
-- Result: the ten names per position with the most boom games, most first
--
-- A boom is a game with at least 1.5 times the points we predicted, and at least 5 more points.
-- Needs the all_results table, which make_insights.py makes from the results queries

WITH counts AS (
    SELECT position, player_id, name, team, MAX(week) AS last_week, COUNT(*) AS games,
           SUM(actual >= predicted * 1.5 AND actual >= predicted + 5) AS booms,
           AVG(actual) AS average
    FROM all_results
    GROUP BY position, player_id
),
ranked AS (
    SELECT c.*, ROW_NUMBER() OVER (PARTITION BY position ORDER BY booms DESC, average DESC) AS place
    FROM counts c WHERE booms > 0
)

SELECT position, team, name, booms || ' of ' || games || ' games' AS note, booms AS value,
       (SELECT MAX(week) FROM all_results) AS last_week
FROM ranked
WHERE place <= 10
ORDER BY position, place;
