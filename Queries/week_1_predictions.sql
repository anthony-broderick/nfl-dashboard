-- Goal: how many fantasy points will everyone score in next season's Week 1?
-- Result: the ten best at each position. Empty until the league announces the games
--
-- Starts from the season prediction and moves it a third of the way toward how much more or less than usual
-- the opponent gave up this season. Kickers aren't changed. Needs the season_predictions and fantasy tables

WITH sides AS (
    SELECT season, home_team AS team, away_team AS opponent, 'vs. ' || away_team AS matchup FROM next_games WHERE week = 1
    UNION ALL SELECT season, away_team, home_team, 'at ' || home_team FROM next_games WHERE week = 1
),
allowed AS (
    SELECT opponent AS team, position, SUM(points) / COUNT(DISTINCT week) AS points FROM fantasy WHERE position <> 'K' GROUP BY opponent, position
    UNION ALL      -- a defense scores more against an offense that scores less
    SELECT game_team, 'DEF', 1000.0 / (SUM(points) / COUNT(DISTINCT week)) FROM fantasy WHERE position <> 'K' GROUP BY game_team
),
scored AS (
    SELECT p.position, p.player, p.team, s.season, s.matchup,
           p.value * (1 + COALESCE(a.points / (SELECT AVG(points) FROM allowed x WHERE x.position = p.position) - 1, 0) / 3) AS predicted_points
    FROM season_predictions p JOIN sides s ON s.team = p.team
    LEFT JOIN allowed a ON a.team = s.opponent AND a.position = p.position
),
-- only one quarterback and one kicker per team can start
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY predicted_points DESC, player) AS place
    FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY position, team ORDER BY predicted_points DESC, player) AS depth FROM scored)
    WHERE depth = 1 OR position NOT IN ('QB', 'K')
)

SELECT * FROM ranked WHERE place <= 10 ORDER BY position, place;
