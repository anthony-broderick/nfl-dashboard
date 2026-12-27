-- Goal: whose predictions were closer to the real points, ours or Sleeper's?
-- Result: one row per team per position per finished week, newest week first
--
-- Sleeper gives expected stats, so both sides get the same scoring (the default on the
-- Fantasy pages). make_insights.py fills def_results, k_results and qb_results first.

WITH sleeper AS (
    SELECT week, team, position, name,
           CASE position
               WHEN 'K' THEN (fgm_0_19 + fgm_20_29 + fgm_30_39) * 3 + fgm_40_49 * 4 + fgm_50p * 5 + xpm * 1
               WHEN 'QB' THEN pass_yd * 0.04 + pass_td * 4 - pass_int * 1 + rush_yd * 0.1 + rush_td * 6
                              + (pass_2pt + rush_2pt) * 2 - fum_lost * 2
               ELSE sack * 1 + [int] * 2 + fum_rec * 2 + (def_td + st_td) * 6 + safe * 2 + blk_kick * 2
                    -- it expects one score allowed, so that picks the points-allowed tier
                    + CASE WHEN pts_allow < 0.5 THEN 10 WHEN pts_allow < 6.5 THEN 7 WHEN pts_allow < 13.5 THEN 4
                           WHEN pts_allow < 20.5 THEN 1 WHEN pts_allow < 27.5 THEN 0 WHEN pts_allow < 34.5 THEN -1
                           ELSE -4 END
           END AS points
    FROM sleeper_projections
    WHERE season = (SELECT MAX(season) FROM games)
)

-- JOIN keeps only the games both of us predicted, so the comparison is fair
SELECT 'DEF' AS position, r.week, r.team, r.name,
       r.predicted AS ours, ROUND(s.points, 1) AS sleeper, r.actual,
       ROUND(ABS(r.predicted - r.actual), 1) AS our_miss,
       ROUND(ABS(ROUND(s.points, 1) - r.actual), 1) AS sleeper_miss
FROM def_results r
JOIN sleeper s ON s.week = r.week AND s.team = r.team AND s.position = 'DEF'
UNION ALL
SELECT 'K', r.week, r.team, r.name,
       r.predicted, ROUND(s.points, 1), r.actual,
       ROUND(ABS(r.predicted - r.actual), 1),
       ROUND(ABS(ROUND(s.points, 1) - r.actual), 1)
FROM k_results r
JOIN sleeper s ON s.week = r.week AND s.team = r.team AND s.position = 'K' AND s.name = r.name
UNION ALL
SELECT 'QB', r.week, r.team, r.name,
       r.predicted, ROUND(s.points, 1), r.actual,
       ROUND(ABS(r.predicted - r.actual), 1),
       ROUND(ABS(ROUND(s.points, 1) - r.actual), 1)
FROM qb_results r
JOIN sleeper s ON s.week = r.week AND s.team = r.team AND s.position = 'QB' AND s.name = r.name
ORDER BY 1, 2 DESC, 5 DESC, 3;
