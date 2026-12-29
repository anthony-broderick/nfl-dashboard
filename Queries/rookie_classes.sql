-- Goal: which team's rookies score the most fantasy points?
-- Result: the ten best rookie classes this season
--
-- Needs the fantasy table (see fantasy_points.sql). Kickers don't count

WITH rookies AS (
    SELECT team, player, SUM(points) AS points FROM fantasy WHERE rookie = 1 AND position <> 'K' GROUP BY player_id
)

SELECT team, team AS name, 'led by ' || player AS note, SUM(points) AS value, MAX(points) AS most,      -- the MAX picks the player
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM rookies GROUP BY team ORDER BY value DESC LIMIT 10;
