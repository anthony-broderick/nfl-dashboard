-- Goal: which defenses, kickers and teams got a good schedule for next season?
-- Result: one row per team and week. Empty until the league announces the games
--
-- allowed = fantasy points per game the opponent's offense scored this season, a high number is hard for a defense.
-- Needs the fantasy table

WITH sides AS (
    SELECT season, week, home_team AS team, away_team AS opponent, home_rest - away_rest AS extra_rest, home_rest AS rest, roof FROM next_games
    UNION ALL
    SELECT season, week, away_team, home_team, away_rest - home_rest, away_rest, roof FROM next_games
),
offense AS (SELECT game_team AS team, SUM(points) / COUNT(DISTINCT week) AS points FROM fantasy GROUP BY game_team)

SELECT s.season, s.week, s.team, s.opponent, s.extra_rest, s.rest, COALESCE(s.roof, 'closed') <> 'outdoors' AS indoors, o.points,
       AVG(o.points) OVER (PARTITION BY s.team) AS average
FROM sides s JOIN offense o ON o.team = s.opponent
ORDER BY average, s.team, s.week;
