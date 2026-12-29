-- Goal: do kickers get worse with age?
-- Result: one row per age group, with field goals made since 2010

WITH aged AS (
    SELECT s.fg_made, s.fg_att, s.player_id, s.season - CAST(substr(p.birth_date, 1, 4) AS INTEGER) AS age
    FROM seasons s JOIN people p ON p.player_id = s.player_id WHERE s.fg_att > 0 AND p.birth_date IS NOT NULL
)

SELECT CASE WHEN age <= 24 THEN '24 or younger' WHEN age <= 27 THEN '25 to 27' WHEN age <= 30 THEN '28 to 30' WHEN age <= 33 THEN '31 to 33'
            WHEN age <= 36 THEN '34 to 36' WHEN age <= 39 THEN '37 to 39' ELSE '40 or older' END AS name,
       SUM(fg_att) || ' tries' AS note, SUM(fg_made) * 1.0 / SUM(fg_att) AS value
FROM aged GROUP BY 1 ORDER BY MIN(age);
