-- Goal: which fantasy defenses score about the same every week?
-- Result: one row per team, with its average and how far a normal week is from it, in points
--
-- Needs the all_results table, which make_insights.py makes from our past predictions

WITH scores AS (
    SELECT team, week, actual, AVG(actual) OVER (PARTITION BY team) AS average FROM all_results WHERE position = 'def'
)

SELECT team, average, AVG(ABS(actual - average)) AS swing, (SELECT MAX(week) FROM all_results) AS last_week
FROM scores GROUP BY team HAVING COUNT(*) >= 4;
