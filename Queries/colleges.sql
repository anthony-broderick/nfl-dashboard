-- Goal: which colleges' players score the most fantasy points?
-- Result: the ten best colleges
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH totals AS (
    -- some players list several schools, and the main one is first
    SELECT CASE WHEN instr(p.college, ';') THEN substr(p.college, 1, instr(p.college, ';') - 1) ELSE p.college END AS college,
           f.player, SUM(f.points) AS points
    FROM fantasy f
    JOIN players p ON p.player_id = f.player_id
    WHERE f.position <> 'K' AND p.college IS NOT NULL AND p.college NOT IN ('NA', '')
    GROUP BY f.player_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY college ORDER BY points DESC) AS place FROM totals
)

SELECT ranked.college AS name,
       (SELECT color FROM college_colors c WHERE c.college = ranked.college) AS color,
       ROUND(SUM(points)) AS value,
       COUNT(*) || ' players, led by ' || MAX(CASE WHEN place = 1 THEN player END) AS note,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM ranked
GROUP BY ranked.college
ORDER BY value DESC
LIMIT 10;
