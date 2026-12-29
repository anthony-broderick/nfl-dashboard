-- Goal: do players do better on their birthday?
-- Result: one row per player who averages 5+ fantasy points and played on his birthday this season
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH averages AS (
    SELECT player_id, AVG(points) AS average FROM fantasy GROUP BY player_id
)

SELECT f.team,
       f.player || printf(', %.1f', f.points) AS note,
       f.points - a.average AS value,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM fantasy f
JOIN players p ON p.player_id = f.player_id
JOIN games g ON g.game_id = f.game_id
JOIN averages a ON a.player_id = f.player_id
WHERE substr(p.birth_date, 6) = substr(g.gameday, 6) AND a.average >= 5 AND f.position <> 'K'
ORDER BY value DESC;
