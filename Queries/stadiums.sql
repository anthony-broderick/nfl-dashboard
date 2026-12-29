-- Goal: which stadiums see the most points?
-- Result: the ten highest-scoring stadiums still in use, since 1999

SELECT stadium AS name, COUNT(*) || ' games' AS note, AVG(home_score + away_score) AS value
FROM game_history
WHERE home_score IS NOT NULL
  AND stadium IN (SELECT stadium FROM game_history WHERE season = (SELECT MAX(season) FROM game_history) AND location = 'Home')
GROUP BY stadium HAVING COUNT(*) >= 20
ORDER BY value DESC LIMIT 10;
