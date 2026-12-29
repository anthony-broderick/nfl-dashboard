-- Goal: how did every Super Bowl since the 1999 season end?
-- Result: one row per Super Bowl, newest first. Teams that moved have today's abbreviation

WITH moved AS (
    SELECT 'STL' AS old, 'LA' AS new UNION ALL SELECT 'SD', 'LAC' UNION ALL SELECT 'OAK', 'LV'
),
finals AS (
    SELECT substr(gameday, 1, 4) AS year, home_score > away_score AS home_won, *
    FROM game_history
    WHERE game_type = 'SB' AND home_score IS NOT NULL
),
sides AS (
    SELECT year,
           CASE WHEN home_won THEN home_team ELSE away_team END AS winner,
           CASE WHEN home_won THEN away_team ELSE home_team END AS loser,
           MAX(home_score, away_score) AS winner_score,
           MIN(home_score, away_score) AS loser_score
    FROM finals
)

SELECT year, COALESCE(w.new, winner) AS winner, winner_score, COALESCE(l.new, loser) AS loser, loser_score
FROM sides
LEFT JOIN moved w ON w.old = winner
LEFT JOIN moved l ON l.old = loser
ORDER BY year DESC;
