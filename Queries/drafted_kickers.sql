-- Goal: are drafted kickers better?
-- Result: two rows: field goals made since 2010 by drafted and undrafted kickers

SELECT CASE WHEN p.draft_round IS NULL THEN 'Undrafted' ELSE 'Drafted' END AS name,
       COUNT(DISTINCT p.player_id) || ' kickers' AS note, SUM(s.fg_made) * 1.0 / SUM(s.fg_att) AS value
FROM seasons s JOIN people p ON p.player_id = s.player_id
WHERE s.fg_att > 0 AND p.position = 'K'
GROUP BY 1 ORDER BY name;
