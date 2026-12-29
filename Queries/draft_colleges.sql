-- Goal: which colleges had the most players drafted in the newest class?
-- Result: the ten colleges with the most picks

SELECT p.college AS name, 'first: ' || p.name || ', pick ' || MIN(p.pick) AS note, COUNT(*) AS value, p.season,
       (SELECT color FROM college_colors c WHERE c.college = p.college) AS color
FROM draft p
WHERE p.season = (SELECT MAX(season) FROM draft) AND p.college IS NOT NULL
GROUP BY p.college ORDER BY value DESC, MIN(p.pick) LIMIT 10;
