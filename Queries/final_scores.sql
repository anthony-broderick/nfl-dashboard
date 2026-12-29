-- Goal: which final scores happen the most?
-- Result: the ten most common final scores since 1999, most common first

WITH scores AS (
    SELECT MAX(home_score, away_score) AS winner, MIN(home_score, away_score) AS loser, season
    FROM game_history WHERE home_score IS NOT NULL
)

SELECT winner || '-' || loser AS name,
       '1 in ' || CAST(ROUND((SELECT COUNT(*) FROM scores) * 1.0 / COUNT(*)) AS INTEGER) || ' games, last in ' || MAX(season) AS note,
       COUNT(*) AS value
FROM scores
GROUP BY winner, loser
ORDER BY value DESC, winner DESC
LIMIT 10;
