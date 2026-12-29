-- Goal: how close were our predictions this season at every position?
-- Result: one row per position, with the share of games within 5 points and the biggest surprises
--
-- Needs the all_results table, which make_insights.py makes from the results queries

SELECT position, COUNT(*) AS games,
       AVG(ABS(difference) <= 5) AS close,
       AVG(difference > 5) AS over,
       AVG(difference < -5) AS under,
       AVG(ABS(difference)) AS miss,
       (SELECT MAX(week) FROM all_results) AS last_week
FROM (SELECT *, actual - predicted AS difference FROM all_results)
GROUP BY position;
