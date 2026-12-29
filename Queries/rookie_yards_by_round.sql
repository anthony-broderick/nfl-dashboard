-- Goal: how much does draft position matter in the first year?
-- Result: one row per position and round, with average rookie yards since 2010

SELECT s.position, COALESCE('Round ' || p.draft_round, 'Undrafted') AS name,
       COUNT(*) || ' rookies' AS note, AVG(s.rushing_yards + s.receiving_yards) AS value
FROM seasons s JOIN people p ON p.player_id = s.player_id
WHERE s.season = p.rookie_season AND s.position IN ('RB', 'WR')
GROUP BY s.position, p.draft_round
ORDER BY s.position, COALESCE(p.draft_round, 8);
