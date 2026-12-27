-- Goal: which drafted rookies at the fantasy positions play a lot, for where they were picked?
-- Result: one row for each of the 32 with the most snaps
--
-- Needs the player_snaps table, which make_insights.py makes from player_snaps.sql.

SELECT player, team, position, last_week, draft_pick,
       ROUND(season_share, 4) AS season_share
FROM player_snaps
WHERE rookie = 1
  AND draft_pick IS NOT NULL
  AND position IN ('QB', 'RB', 'WR', 'TE')
ORDER BY snaps DESC, player
LIMIT 32;
