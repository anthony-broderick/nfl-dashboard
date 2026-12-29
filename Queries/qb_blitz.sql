-- Goal: which quarterbacks punish the blitz, and which ones only do well without it?
-- Result: one row per QB with enough dropbacks to judge

WITH qbs AS (
    SELECT p.passer AS qb,
           p.posteam AS team,            -- SQLite takes this from the MAX(week) row
           MAX(p.week) AS last_week,
           COUNT(*) AS dropbacks,
           SUM(f.n_blitzers > 0) AS blitzed,
           AVG(CASE WHEN f.n_blitzers > 0 THEN p.qb_epa END) AS blitzed_epa,
           AVG(CASE WHEN f.n_blitzers = 0 THEN p.qb_epa END) AS calm_epa
    FROM plays p
    JOIN ftn_charting f ON f.game_id = p.game_id AND f.play_id = p.play_id
    WHERE p.qb_dropback = 1
      AND p.season_type = 'REG'
      AND p.passer_id IS NOT NULL
      AND f.n_blitzers IS NOT NULL
    GROUP BY p.passer_id
)

SELECT qb, team, last_week, dropbacks, blitzed,
       ROUND(blitzed_epa, 4) AS blitzed_epa,
       ROUND(calm_epa, 4) AS calm_epa
FROM qbs
-- 14 a week is the NFL's own cutoff for its passing leaders
WHERE dropbacks >= 14 * (SELECT MAX(last_week) FROM qbs)
ORDER BY blitzed_epa DESC;
