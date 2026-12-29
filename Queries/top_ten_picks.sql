-- Goal: what happens to top ten picks?
-- Result: one row per pick number, with how many made a Pro Bowl. Classes since 2010 that have had at least three seasons

SELECT 'Pick ' || pick AS name, SUM(COALESCE(probowls, 0) > 0) || ' of ' || COUNT(*) AS note, AVG(COALESCE(probowls, 0) > 0) AS value
FROM draft WHERE pick <= 10 AND season BETWEEN 2010 AND (SELECT MAX(season) FROM seasons) - 3
GROUP BY pick ORDER BY pick;
