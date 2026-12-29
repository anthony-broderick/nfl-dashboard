-- Goal: which position helps a fantasy team right away?
-- Result: one row per position, with how often a rookie drafted in the first two rounds scores 10 points a game. Since 2010
--
-- Full point per catch

SELECT CASE s.position WHEN 'QB' THEN 'Quarterbacks' WHEN 'RB' THEN 'Running backs' WHEN 'WR' THEN 'Receivers' ELSE 'Tight ends' END AS name,
       SUM(s.points >= 10 * s.games) || ' of ' || COUNT(*) || ' rookies' AS note, AVG(s.points >= 10 * s.games) AS value
FROM seasons s JOIN people p ON p.player_id = s.player_id
WHERE s.season = p.rookie_season AND p.draft_round <= 2 AND s.position IN ('QB', 'RB', 'WR', 'TE') AND s.games >= 4
GROUP BY s.position ORDER BY value DESC;
