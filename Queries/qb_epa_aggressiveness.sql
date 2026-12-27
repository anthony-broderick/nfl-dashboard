-- Goal: do quarterbacks who throw into tight windows play better or worse?
-- Result: one row per QB with enough dropbacks to judge
--
-- EPA (expected points added) = how much each play helped his team score.
-- Aggressiveness = share of passes thrown with a defender within a yard of the receiver

WITH qbs AS (
    SELECT passer_id,
           passer AS qb,
           posteam AS team,            -- SQLite takes this from the MAX(week) row
           MAX(week) AS last_week,
           COUNT(*) AS dropbacks,
           AVG(qb_epa) AS epa_per_dropback
    FROM plays
    WHERE qb_dropback = 1
      AND season_type = 'REG'
      AND passer_id IS NOT NULL
    GROUP BY passer_id
)

SELECT q.qb, q.team, q.last_week, q.dropbacks,
       ROUND(n.aggressiveness / 100, 4) AS aggressiveness,
       ROUND(q.epa_per_dropback, 4) AS epa_per_dropback
FROM qbs q
JOIN ngs_passing n ON n.passer_id = q.passer_id      -- season totals, one row per QB
-- 14 a week is the NFL's own cutoff for its passing leaders
WHERE q.dropbacks >= 14 * (SELECT MAX(last_week) FROM qbs)
ORDER BY epa_per_dropback DESC;
