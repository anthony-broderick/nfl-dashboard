-- Goal: does size matter for quarterbacks and running backs?
-- Result: one row per busy quarterback (height, points added per dropback) and back (weight, yards after contact per carry)

WITH backs AS (
    SELECT p.player_id, SUM(r.rushing_yards_after_contact) * 1.0 / SUM(r.carries) AS after_contact, SUM(r.carries) AS carries
    FROM pfr_rushing r JOIN players p ON p.pfr_id = r.pfr_player_id WHERE p.position = 'RB' GROUP BY p.player_id
),
passers AS (
    SELECT passer_id AS player_id, AVG(qb_epa) AS epa, COUNT(*) AS dropbacks
    FROM plays WHERE season_type = 'REG' AND qb_dropback = 1 GROUP BY passer_id
),
last AS (SELECT MAX(week) AS week FROM player_games)

SELECT 'QB' AS position, p.last_name AS player, p.team, p.height AS size, q.epa AS value, (SELECT week FROM last) AS last_week
FROM passers q JOIN players p ON p.player_id = q.player_id
WHERE p.position = 'QB' AND q.dropbacks >= 22 * (SELECT week FROM last)
UNION ALL
SELECT * FROM (
    SELECT 'RB', p.last_name, p.team, p.weight, b.after_contact, (SELECT week FROM last)
    FROM backs b JOIN players p ON p.player_id = b.player_id ORDER BY b.carries DESC LIMIT 30);
