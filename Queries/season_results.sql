-- Goal: over the whole season, how close were our predictions for everyone we predict?
-- Result: one row per name we predicted in at least half of the weeks
--
-- Needs the all_results table, which make_insights.py makes from the results queries

SELECT position, name,
       team, MAX(week) AS his_last_week,        -- SQLite takes the team from the MAX(week) row
       (SELECT MIN(week) FROM all_results) AS first_week,
       (SELECT MAX(week) FROM all_results) AS week,
       SUM(predicted) AS predicted,
       SUM(actual) AS actual,
       SUM(actual) - SUM(predicted) AS difference
FROM all_results
GROUP BY position, player_id
HAVING COUNT(*) * 2 >= (SELECT COUNT(DISTINCT week) FROM all_results)
ORDER BY position, difference DESC;
