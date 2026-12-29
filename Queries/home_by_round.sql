-- Goal: does playing at home help more in the playoffs?
-- Result: one row per round, since 1999. Games at neutral stadiums are left out, so there is no Super Bowl

SELECT CASE game_type WHEN 'REG' THEN 'Regular season' WHEN 'WC' THEN 'Wild card' WHEN 'DIV' THEN 'Divisional'
                      ELSE 'Conference title' END AS name,
       AVG(CASE WHEN home_score > away_score THEN 1.0 WHEN home_score = away_score THEN 0.5 ELSE 0 END) AS value,
       COUNT(*) || ' games' AS note
FROM game_history
WHERE location = 'Home' AND home_score IS NOT NULL
GROUP BY game_type
ORDER BY MIN(week), COUNT(*) DESC;
