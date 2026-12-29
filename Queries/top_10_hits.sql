-- Goal: how many of our weekly top 10s really finished in the top 10?
-- Result: one row per week, with a column per position
--
-- Needs the fantasy and all_results tables, which make_insights.py makes

WITH ours AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position, week ORDER BY predicted DESC, player_id) AS place FROM all_results
),
everyone AS (
    SELECT LOWER(position) AS position, week, player AS name, points FROM fantasy
    UNION ALL
    SELECT position, week, name, actual FROM all_results WHERE position = 'def'
),
-- the score of the 10th best that week. Ties with it count
tenth AS (
    SELECT position, week, MIN(points) AS points
    FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY position, week ORDER BY points DESC) AS place FROM everyone)
    WHERE place <= 10 GROUP BY position, week
),
hits AS (
    SELECT o.position, o.week, SUM(ROUND(o.actual, 1) >= ROUND(t.points, 1)) AS hits
    FROM ours o JOIN tenth t ON t.position = o.position AND t.week = o.week
    WHERE o.place <= 10 GROUP BY o.position, o.week
)

SELECT week, MAX(CASE position WHEN 'qb' THEN hits END) AS qb, MAX(CASE position WHEN 'rb' THEN hits END) AS rb,
       MAX(CASE position WHEN 'wr' THEN hits END) AS wr, MAX(CASE position WHEN 'te' THEN hits END) AS te,
       MAX(CASE position WHEN 'def' THEN hits END) AS def, MAX(CASE position WHEN 'k' THEN hits END) AS k
FROM hits GROUP BY week ORDER BY week;
