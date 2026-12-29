-- Goal: which teams surprise us the most?
-- Result: the ten teams with the biggest average miss between our predictions and the real points
--
-- Needs the all_results table, which make_insights.py makes from the results queries

SELECT team, team AS name, COUNT(*) || ' predictions' AS note, AVG(ABS(actual - predicted)) AS value,
       (SELECT MAX(week) FROM all_results) AS last_week
FROM all_results
GROUP BY team ORDER BY value DESC LIMIT 10;
