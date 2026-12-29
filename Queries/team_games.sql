-- Goal: how did every game go for both teams? The charts about margins, luck and betting lines use this
-- Result: one row per team per finished game this season

WITH sides AS (
    -- spread_line = how many points the home team was expected to win by
    SELECT week, home_team AS team, away_team AS opponent, 1 AS home,
           home_score AS scored, away_score AS allowed, spread_line AS expected
    FROM games
    WHERE game_type = 'REG' AND home_score IS NOT NULL AND season = (SELECT MAX(season) FROM games)
    UNION ALL
    SELECT week, away_team, home_team, 0, away_score, home_score, -spread_line
    FROM games
    WHERE game_type = 'REG' AND home_score IS NOT NULL AND season = (SELECT MAX(season) FROM games)
)

SELECT team, week, opponent, home, scored, allowed,
       scored - allowed AS margin,
       expected
FROM sides
ORDER BY team, week;
