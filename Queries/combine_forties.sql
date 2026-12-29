-- Goal: who ran the fastest at the newest combine?
-- Result: the ten fastest 40 times, fastest first

SELECT c.name, c.position || ', ' || c.college AS note, c.forty AS value, c.season,
       (SELECT color FROM college_colors k WHERE k.college = c.college) AS color
FROM combine c
WHERE c.season = (SELECT MAX(season) FROM combine WHERE forty IS NOT NULL) AND c.forty IS NOT NULL
ORDER BY c.forty, c.name LIMIT 10;
