-- Goal: which defenses give up the most fantasy points to each position?
-- Result: one row per defense, softest first
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH weekly AS (
    SELECT opponent AS team, week,
           SUM(CASE WHEN position = 'QB' THEN points ELSE 0 END) AS qb,
           SUM(CASE WHEN position = 'RB' THEN points ELSE 0 END) AS rb,
           SUM(CASE WHEN position = 'WR' THEN points ELSE 0 END) AS wr,
           SUM(CASE WHEN position = 'TE' THEN points ELSE 0 END) AS te
    FROM fantasy
    WHERE position <> 'K'
    GROUP BY opponent, week
)

SELECT team, (SELECT MAX(week) FROM weekly) AS last_week,
       ROUND(AVG(qb + rb + wr + te), 1) AS total,
       ROUND(AVG(qb), 1) AS qb,
       ROUND(AVG(rb), 1) AS rb,
       ROUND(AVG(wr), 1) AS wr,
       ROUND(AVG(te), 1) AS te
FROM weekly
GROUP BY team
ORDER BY total DESC;
