-- Goal: which quarterbacks throw deep, and which ones are accurate?
-- Result: one row per QB with enough dropbacks to judge
--
-- CPOE (completion percentage over expected) = how many more passes he completes than an
-- average QB would on the same throws

WITH qbs AS (
    SELECT passer_id,
           passer AS qb,
           posteam AS team,            -- SQLite takes this from the MAX(week) row
           MAX(week) AS last_week,
           COUNT(*) AS dropbacks,
           AVG(CASE WHEN sack = 0 THEN air_yards >= 20 END) AS deep_rate,
           AVG(cpoe) / 100 AS cpoe
    FROM plays
    WHERE qb_dropback = 1
      AND season_type = 'REG'
      AND passer_id IS NOT NULL
    GROUP BY passer_id
)

SELECT qb, team, last_week, dropbacks,
       ROUND(deep_rate, 4) AS deep_rate,
       ROUND(cpoe, 4) AS cpoe
FROM qbs
-- 14 a week is the NFL's own cutoff for its passing leaders
WHERE dropbacks >= 14 * (SELECT MAX(last_week) FROM qbs)
ORDER BY cpoe DESC;
