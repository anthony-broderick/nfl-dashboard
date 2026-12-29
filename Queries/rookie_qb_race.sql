-- Goal: how are the rookie quarterbacks doing, week by week?
-- Result: one row per week for the four who drop back the most, with their points added so far (EPA)

WITH drops AS (
    SELECT q.passer_id AS player_id, q.week, q.qb_epa FROM plays q JOIN players p ON p.player_id = q.passer_id
    WHERE q.season_type = 'REG' AND q.qb_dropback = 1 AND p.rookie = 1 AND p.position = 'QB'
),
busiest AS (
    SELECT player_id, SUM(qb_epa) AS total FROM drops GROUP BY player_id HAVING COUNT(*) >= 50 ORDER BY COUNT(*) DESC, player_id LIMIT 4
),
ranked AS (
    SELECT player_id, ROW_NUMBER() OVER (ORDER BY total DESC, player_id) AS place FROM busiest
)

SELECT r.place, substr(p.full_name, 1, 1) || '.' || p.last_name AS player, p.team, w.week,
       COALESCE((SELECT SUM(qb_epa) FROM drops d WHERE d.player_id = r.player_id AND d.week <= w.week), 0) AS yards
FROM ranked r JOIN players p ON p.player_id = r.player_id
CROSS JOIN (SELECT DISTINCT week FROM plays WHERE season_type = 'REG') w
ORDER BY r.place, w.week;
