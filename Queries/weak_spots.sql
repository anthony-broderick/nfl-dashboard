-- Goal: where is each defense weak?
-- Result: one row per team. Every number is what it allows, so high is bad

WITH snaps AS (
    SELECT * FROM plays WHERE season_type = 'REG' AND defteam IS NOT NULL
)

SELECT defteam AS team, MAX(week) AS last_week,
       SUM(CASE WHEN play_type = 'run' THEN yards_gained END) * 1.0 / COUNT(DISTINCT game_id) AS run_yards,
       SUM(CASE WHEN play_type = 'pass' THEN yards_gained END) * 1.0 / COUNT(DISTINCT game_id) AS pass_yards,
       AVG(CASE WHEN down = 3 AND play_type IN ('run', 'pass') THEN third_down_converted END) * 100 AS third_downs,
       SUM(play_type IN ('run', 'pass') AND yards_gained >= 20) * 1.0 / COUNT(DISTINCT game_id) AS big_plays,
       SUM(touchdown = 1 AND td_team = posteam) * 1.0 / COUNT(DISTINCT game_id) AS touchdowns
FROM snaps GROUP BY defteam ORDER BY AVG(CASE WHEN play_type IN ('run', 'pass') THEN epa END) DESC;
