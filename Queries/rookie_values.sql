-- Goal: which rookies gave more than their draft pick promised?
-- Result: the 30 drafted rookies with the most fantasy points this season
--
-- Needs the fantasy table (see fantasy_points.sql)

SELECT f.player, f.team, p.draft_pick, SUM(f.points) AS points, (SELECT MAX(week) FROM fantasy) AS last_week
FROM fantasy f JOIN players p ON p.player_id = f.player_id
WHERE f.rookie = 1 AND p.draft_pick IS NOT NULL AND f.position <> 'K'
GROUP BY f.player_id ORDER BY points DESC LIMIT 30;
