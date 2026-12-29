-- Goal: who had the best mix of size and speed at the combine, and what came next?
-- Result: the ten best speed scores by backs, receivers and tight ends in the last ten classes, with their yards since
--
-- Speed score = weight x 200 / 40 time to the fourth power. About 100 is normal for a back

SELECT c.name, c.position || ' ' || c.season || ', ' || COALESCE(CAST(SUM(s.rushing_yards + s.receiving_yards) AS INTEGER), 0) || ' yards since' AS note,
       c.weight * 200.0 / (c.forty * c.forty * c.forty * c.forty) AS value,
       (SELECT color FROM college_colors k WHERE k.college = c.college) AS color
FROM combine c
JOIN people p ON p.pfr_id = c.pfr_id
LEFT JOIN seasons s ON s.player_id = p.player_id
WHERE c.position IN ('RB', 'WR', 'TE') AND c.forty IS NOT NULL AND c.weight IS NOT NULL
  AND c.season > (SELECT MAX(season) FROM combine) - 10
GROUP BY c.pfr_id ORDER BY value DESC LIMIT 10;
