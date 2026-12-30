-- Goal: which division has outscored everyone else?
-- Result: one row per team, best division first, with the points it has won or lost by this season and its division's total
--
-- Games inside a division cancel out in the total

WITH sides AS (
    SELECT week, home_team AS team, home_score - away_score AS margin FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT week, away_team, away_score - home_score FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
)

SELECT d.division, d.team, SUM(s.margin) AS value,
       SUM(SUM(s.margin)) OVER (PARTITION BY d.division) AS total,
       MAX(MAX(s.week)) OVER () AS last_week
FROM sides s JOIN divisions d ON d.team = s.team
GROUP BY d.team ORDER BY total DESC, d.division, value DESC, d.team;
