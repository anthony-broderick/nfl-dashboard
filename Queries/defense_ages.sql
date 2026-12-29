-- Goal: which defenses are old and which are young?
-- Result: one row per team: how many years older than the average defense it is. More snaps count more

WITH ages AS (
    SELECT s.team, SUM(s.defense_snaps * (julianday((SELECT MAX(season) FROM games) || '-09-01') - julianday(p.birth_date)) / 365.25)
                   / SUM(s.defense_snaps) AS age
    FROM snaps s JOIN players p ON p.pfr_id = s.pfr_player_id
    WHERE p.birth_date IS NOT NULL AND s.defense_snaps > 0 GROUP BY s.team
)

SELECT team, ROUND(age, 1) || ' years old' AS note, age - (SELECT AVG(age) FROM ages) AS value FROM ages;
