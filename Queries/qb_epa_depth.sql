-- Goal: do quarterbacks who throw farther downfield play better or worse?
-- Result: one row per QB with enough dropbacks to judge
--
-- EPA (expected points added) = how much each play helped his team score.
-- Air yards = how far past the line of scrimmage the pass was thrown, caught or not

WITH qbs AS (
    SELECT passer_id,
           passer AS qb,
           posteam AS team,            -- SQLite takes this from the MAX(week) row
           MAX(week) AS last_week,
           COUNT(*) AS dropbacks,
           AVG(CASE WHEN sack = 0 THEN air_yards END) AS throw_depth,
           AVG(qb_epa) AS epa_per_dropback
    FROM plays
    WHERE qb_dropback = 1
      AND season_type = 'REG'
      AND passer_id IS NOT NULL
    GROUP BY passer_id
)

SELECT qb, team, last_week, dropbacks,
       ROUND(throw_depth, 2) AS throw_depth,
       ROUND(epa_per_dropback, 4) AS epa_per_dropback
FROM qbs
-- 14 a week is the NFL's own cutoff for its passing leaders
WHERE dropbacks >= 14 * (SELECT MAX(last_week) FROM qbs)
ORDER BY epa_per_dropback DESC;
