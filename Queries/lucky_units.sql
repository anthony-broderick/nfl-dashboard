-- Goal: which defenses and kickers played better or worse than their fantasy points say?
-- Result: one row per defense and kicker: his place in fantasy points and his place in what usually lasts
--
-- For defenses what lasts is the points added they allow per play (EPA). For kickers it is how often they get to kick.
-- Needs the all_results and season_predictions tables

WITH defense AS (
    SELECT defteam AS team, AVG(epa) AS allowed, MAX(season) + 1 AS season FROM plays
    WHERE season_type = 'REG' AND play_type IN ('run', 'pass') GROUP BY defteam
),
defenses AS (
    SELECT 'DEF' AS position, d.team, d.team AS player, d.season,
           ROW_NUMBER() OVER (ORDER BY d.allowed) AS lasting,
           ROW_NUMBER() OVER (ORDER BY (SELECT AVG(actual) FROM all_results a WHERE a.position = 'def' AND a.team = d.team) DESC) AS fantasy
    FROM defense d
),
kickers AS (
    SELECT 'K', p.team, p.player, p.season,
           ROW_NUMBER() OVER (ORDER BY s.fg_att * 1.0 / s.games DESC),
           ROW_NUMBER() OVER (ORDER BY p.before DESC)
    FROM season_predictions p JOIN seasons s ON s.player_id = p.player_id AND s.season = p.season - 1
    WHERE p.position = 'K' AND s.games * 2 >= (SELECT MAX(week) FROM plays WHERE season_type = 'REG')
)

SELECT *, fantasy - lasting AS change FROM (SELECT * FROM defenses UNION ALL SELECT * FROM kickers);
