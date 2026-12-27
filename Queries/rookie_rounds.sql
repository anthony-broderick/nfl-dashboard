-- Goal: how much do rookies play, by draft round and position?
-- Result: one row per round and position with at least two rookies. Round 8 = not drafted
--
-- Needs the player_snaps table, which make_insights.py makes from player_snaps.sql.

SELECT COALESCE(draft_round, 8) AS draft_round, position,
       MAX(last_week) AS last_week,
       COUNT(*) AS rookies,
       ROUND(AVG(season_share), 4) AS season_share
FROM player_snaps
WHERE rookie = 1
  AND (draft_round IS NOT NULL OR status IN ('ACT', 'INA', 'RES'))      -- undrafted ones only if on a team now
GROUP BY COALESCE(draft_round, 8), position
HAVING COUNT(*) >= 2
ORDER BY COALESCE(draft_round, 8), position;
