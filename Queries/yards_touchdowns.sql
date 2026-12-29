-- Goal: who gets the yards, and who gets the touchdowns?
-- Result: the players with the most yards at each position, with their touchdowns
--
-- Quarterbacks count passing and rushing. Needs the fantasy table (see fantasy_points.sql)

WITH totals AS (
    SELECT position, player_id, player, team, SUM(yards) AS yards, SUM(tds) AS tds,
           (SELECT MAX(week) FROM fantasy) AS last_week
    FROM fantasy WHERE position <> 'K'
    GROUP BY player_id
),
ranked AS (
    SELECT t.*, ROW_NUMBER() OVER (PARTITION BY position ORDER BY yards DESC, player_id) AS place FROM totals t
)

SELECT * FROM ranked
WHERE place <= CASE position WHEN 'TE' THEN 24 ELSE 30 END
ORDER BY position, place;
