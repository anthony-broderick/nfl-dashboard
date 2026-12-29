-- Goal: who plays best when it's close at the end?
-- Result: the ten quarterbacks who add the most points in close 4th quarters and overtime
--
-- Close = each team has at least a 10% chance to win before the snap. Needs about 1 such dropback per week

SELECT p.team, substr(p.full_name, 1, 1) || '.' || p.last_name AS name, COUNT(*) || ' dropbacks' AS note, SUM(q.qb_epa) AS value,
       (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM plays q JOIN players p ON p.player_id = q.passer_id
WHERE q.season_type = 'REG' AND q.qb_dropback = 1 AND q.qtr >= 4 AND q.home_wp BETWEEN 0.1 AND 0.9 AND q.qb_epa IS NOT NULL
GROUP BY q.passer_id
HAVING COUNT(*) >= (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AND SUM(q.qb_epa) > 0
ORDER BY value DESC LIMIT 10;
