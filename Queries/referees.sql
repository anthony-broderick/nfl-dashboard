-- Goal: which referee's crew throws the most flags?
-- Result: the ten referees with the most penalties per game, out of the ones with at least 5 games this season

WITH flags AS (
    SELECT game_id, week, SUM(penalty) AS penalties FROM plays WHERE season_type = 'REG' GROUP BY game_id
)

SELECT r.official_name AS name, COUNT(*) || ' games' AS note, AVG(f.penalties) AS value, MAX(f.week) AS last_week
FROM referees r JOIN flags f ON f.game_id = r.game_id
GROUP BY r.official_name
HAVING COUNT(*) >= 5
ORDER BY value DESC, name
LIMIT 10;
