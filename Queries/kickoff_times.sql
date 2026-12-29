-- Goal: do night games have more points than afternoon games?
-- Result: one row per kickoff time (Eastern), since 1999. A few hundred old games have no time and are left out

WITH slots AS (
    SELECT home_score + away_score AS points,
           CASE WHEN gametime < '12' THEN 1 WHEN gametime < '15' THEN 2 WHEN gametime < '18' THEN 3 ELSE 4 END AS slot
    FROM game_history
    WHERE gametime IS NOT NULL AND home_score IS NOT NULL
)

SELECT CASE slot WHEN 1 THEN 'Morning' WHEN 2 THEN '1 PM' WHEN 3 THEN '4 PM' ELSE 'Prime time' END AS name,
       AVG(points) AS value,
       COUNT(*) || ' games' AS note
FROM slots
GROUP BY slot
ORDER BY slot;
