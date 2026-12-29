-- Goal: did the rookies' first game tell the truth?
-- Result: the 24 best rookies who played in Week 1, with those points and their average since
--
-- Needs the fantasy table (see fantasy_points.sql)

SELECT player, team, AVG(CASE WHEN week = 1 THEN points END) AS week_1, AVG(CASE WHEN week > 1 THEN points END) AS since,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM fantasy WHERE rookie = 1 AND position <> 'K'
GROUP BY player_id HAVING week_1 IS NOT NULL AND since IS NOT NULL
ORDER BY since DESC LIMIT 24;
