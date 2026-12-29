-- Goal: how often does a first-round quarterback work out?
-- Result: one row per part of the first round, for classes since 2010 that have had at least three seasons
--
-- Worked out = he was his team's main starter in at least three seasons

SELECT CASE WHEN pick = 1 THEN 'First pick' WHEN pick <= 5 THEN 'Picks 2 to 5' WHEN pick <= 15 THEN 'Picks 6 to 15' ELSE 'Picks 16 to 32' END AS name,
       SUM(seasons_started >= 3) || ' of ' || COUNT(*) AS note, AVG(seasons_started >= 3) AS value
FROM draft
WHERE position = 'QB' AND round = 1 AND season BETWEEN 2010 AND (SELECT MAX(season) FROM seasons) - 3
GROUP BY 1 ORDER BY MIN(pick);
