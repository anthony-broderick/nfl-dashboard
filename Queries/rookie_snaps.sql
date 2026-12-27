-- Goal: which rookies are on the field the most?
-- Result: one row per rookie who has played, most snaps first
--
-- Needs the player_snaps table, which make_insights.py makes from player_snaps.sql.

SELECT player, team, position, games, last_week,
       CAST(snaps AS INTEGER) AS snaps,
       ROUND(game_share, 4) AS game_share      -- share of the team's snaps in games he played
FROM player_snaps
WHERE rookie = 1 AND snaps > 0
ORDER BY snaps DESC, player;
