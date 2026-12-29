-- Goal: which last names fill the league?
-- Result: the ten most common last names among players who played this season

SELECT p.last_name AS name, 'most snaps: ' || p.full_name AS note, COUNT(DISTINCT p.player_id) AS value, MAX(s.snaps) AS most
FROM players p
JOIN (SELECT pfr_player_id, SUM(offense_snaps + defense_snaps) AS snaps FROM snaps GROUP BY pfr_player_id) s ON s.pfr_player_id = p.pfr_id
GROUP BY p.last_name ORDER BY value DESC, most DESC LIMIT 10;
