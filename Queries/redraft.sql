-- Goal: who would go first if the newest draft happened again?
-- Result: the ten rookies with the most fantasy points this season, with the pick each one really was
--
-- Full point per catch. Quarterbacks, running backs, receivers and tight ends only

SELECT s.team, s.player_name AS name, s.position || ', ' || COALESCE('really pick ' || d.pick, 'undrafted') AS note, s.points AS value, s.season
FROM seasons s JOIN people p ON p.player_id = s.player_id
LEFT JOIN draft d ON d.player_id = s.player_id
WHERE s.season = (SELECT MAX(season) FROM seasons) AND p.rookie_season = s.season AND s.position IN ('QB', 'RB', 'WR', 'TE')
ORDER BY s.points DESC LIMIT 10;
