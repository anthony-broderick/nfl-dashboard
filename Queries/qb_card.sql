-- Goal: how do two starting quarterbacks compare?
-- Result: one row per quarterback who has played this season
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

WITH passing AS (
    SELECT player_id, SUM(passing_yards) * 1.0 / COUNT(*) AS yards, SUM(passing_tds) AS tds,
           SUM(passing_interceptions) AS interceptions, SUM(rushing_yards) * 1.0 / COUNT(*) AS rush_yards
    FROM qb_games
    WHERE season = (SELECT MAX(season) FROM games)
    GROUP BY player_id
),
dropbacks AS (
    SELECT passer_id, AVG(qb_epa) AS epa, AVG(sack) AS sack_rate, AVG(cpoe) / 100 AS cpoe
    FROM plays
    WHERE season_type = 'REG' AND qb_dropback = 1 AND passer_id IS NOT NULL
    GROUP BY passer_id
)

SELECT f.player_id, f.player, f.team, AVG(f.points) AS fantasy, SUM(f.points) AS season_points,
       p.yards, p.tds, p.interceptions, p.rush_yards, d.epa, d.sack_rate, d.cpoe
FROM fantasy f
JOIN passing p ON p.player_id = f.player_id
JOIN dropbacks d ON d.passer_id = f.player_id
WHERE f.position = 'QB'
GROUP BY f.player_id;
