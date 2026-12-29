-- Goal: do teams score less in the cold?
-- Result: one row per ten degrees. Only games played outside, since 1999

SELECT CASE WHEN temp < 20 THEN 'Under 20°' WHEN temp >= 90 THEN '90° and up'
            ELSE (temp / 10) || '0s' END AS name,
       AVG(home_score + away_score) AS value,
       COUNT(*) || ' games' AS note
FROM game_history
WHERE temp IS NOT NULL AND roof IN ('outdoors', 'open') AND home_score IS NOT NULL
GROUP BY MIN(MAX(temp / 10, 1), 9)
ORDER BY MIN(temp);
