-- Goal: who gives you a starter's week the most often?
-- Result: the ten players per position with the most weeks among the 12 best at it
--
-- Needs the fantasy table (see fantasy_points.sql)

WITH ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position, week ORDER BY points DESC, player_id) AS place
    FROM fantasy WHERE position <> 'K'
),
counts AS (
    SELECT position, team, player AS name, SUM(place <= 12) AS value, COUNT(*) AS games, AVG(points) AS average
    FROM ranked GROUP BY player_id
),
best AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY value DESC, average DESC) AS place FROM counts
)

SELECT position, team, name, value, 'in ' || games || ' games' AS note, (SELECT MAX(week) FROM fantasy) AS last_week
FROM best WHERE place <= 10 AND value > 0
ORDER BY position, place;
