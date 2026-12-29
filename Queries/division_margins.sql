-- Goal: which division wins the big ones?
-- Result: one row per division, with its average point margin against teams from other divisions this season

WITH sides AS (
    SELECT home_team AS team, away_team AS opponent, home_score - away_score AS margin FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, home_team, away_score - home_score FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
)

SELECT d.division, SUM(margin > 0) || '-' || SUM(margin < 0) || CASE WHEN SUM(margin = 0) > 0 THEN '-' || SUM(margin = 0) ELSE '' END AS record,
       AVG(s.margin) AS value
FROM sides s JOIN divisions d ON d.team = s.team JOIN divisions o ON o.team = s.opponent
WHERE d.division <> o.division GROUP BY d.division ORDER BY value DESC;
