-- Goal: which offenses feed each position?
-- Result: one row per team, with the fantasy points per game its players score at each position
--
-- Needs the fantasy table (see fantasy_points.sql)

SELECT game_team AS team, MAX(week) AS last_week,
       SUM(points) / COUNT(DISTINCT week) AS total,
       SUM(CASE WHEN position = 'QB' THEN points ELSE 0 END) / COUNT(DISTINCT week) AS qb,
       SUM(CASE WHEN position = 'RB' THEN points ELSE 0 END) / COUNT(DISTINCT week) AS rb,
       SUM(CASE WHEN position = 'WR' THEN points ELSE 0 END) / COUNT(DISTINCT week) AS wr,
       SUM(CASE WHEN position = 'TE' THEN points ELSE 0 END) / COUNT(DISTINCT week) AS te
FROM fantasy WHERE position <> 'K'
GROUP BY game_team ORDER BY total DESC;
