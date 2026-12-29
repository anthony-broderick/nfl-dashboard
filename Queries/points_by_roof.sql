-- Goal: do teams score more indoors?
-- Result: one row per kind of stadium, for every game since 1999

SELECT CASE roof WHEN 'dome' THEN 'Always a roof' WHEN 'closed' THEN 'Roof closed' WHEN 'open' THEN 'Roof open' ELSE 'No roof' END AS name,
       COUNT(*) || ' games' AS note, AVG(home_score + away_score) AS value
FROM game_history WHERE home_score IS NOT NULL AND roof IS NOT NULL
GROUP BY roof ORDER BY value DESC;
