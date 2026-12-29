-- Goal: which players score about the same every week, and which ones go up and down?
-- Result: one row per player, the top 30 scorers at each position (24 tight ends)
--
-- Swing = how far a normal week is from his average, in points.
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH averages AS (
    SELECT *,
           AVG(points) OVER (PARTITION BY player_id) AS average,
           COUNT(*) OVER (PARTITION BY player_id) AS games
    FROM fantasy
),
players AS (
    SELECT position, player_id, player, team, average,
           MAX(week) AS his_last_week,        -- SQLite takes the team from this row
           AVG(ABS(points - average)) AS swing,
           ROW_NUMBER() OVER (PARTITION BY position ORDER BY SUM(points) DESC) AS place
    FROM averages
    WHERE games >= (SELECT MAX(week) FROM fantasy) / 2
    GROUP BY player_id
)

SELECT position, player, team,
       ROUND(average, 2) AS average,
       ROUND(swing, 2) AS swing,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM players
WHERE place <= CASE position WHEN 'TE' THEN 24 ELSE 30 END
ORDER BY position, place;
