-- Goal: who is about to break out, and who is about to fall?
-- Result: one row per player: the best young ones who aren't stars yet, and this season's best whose prediction is lower
--
-- Young = he's in his first three seasons and wasn't a top 12 quarterback or tight end, or a top 24 back or receiver.
-- Needs the season_predictions table

SELECT 'young' AS kind, position, player, team, season, before, value, value - before AS change, years, place
FROM season_predictions
WHERE years <= 3 AND place_before > CASE WHEN position IN ('QB', 'TE') THEN 12 ELSE 24 END AND position IN ('QB', 'RB', 'WR', 'TE')
UNION ALL
SELECT 'falling', position, player, team, season, before, value, value - before, years, place
FROM season_predictions
WHERE value < before AND place_before <= CASE WHEN position IN ('QB', 'TE') THEN 15 ELSE 30 END AND position IN ('QB', 'RB', 'WR', 'TE')
ORDER BY position, place;
