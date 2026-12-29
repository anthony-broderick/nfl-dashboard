-- Goal: how hard is each team's schedule for each position?
-- Result: one row per team, week and position, games still to come included. allowed = the fantasy points that
-- week's opponent gives up to the position per game, over the whole season so far
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH allowed AS (
    SELECT opponent AS defense, position, SUM(points) / COUNT(DISTINCT week) AS allowed
    FROM fantasy
    WHERE position <> 'K'
    GROUP BY opponent, position
),
schedule AS (
    SELECT week, home_team AS team, away_team AS opponent FROM games
    WHERE game_type = 'REG' AND season = (SELECT MAX(season) FROM games)
    UNION ALL
    SELECT week, away_team, home_team FROM games
    WHERE game_type = 'REG' AND season = (SELECT MAX(season) FROM games)
)

SELECT a.position, s.team, s.week, s.opponent, a.allowed,
       AVG(a.allowed) OVER (PARTITION BY a.position, s.team) AS average,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM schedule s
JOIN allowed a ON a.defense = s.opponent
ORDER BY a.position, average DESC, s.team, s.week;
