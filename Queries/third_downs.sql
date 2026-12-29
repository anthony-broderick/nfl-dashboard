-- Goal: who keeps drives alive on 3rd down, and who ends them?
-- Result: one row per team. converted = its offense's rate, stopped = its defense's stop rate

WITH tries AS (
    SELECT posteam, defteam, week, third_down_converted AS converted
    FROM plays
    WHERE season_type = 'REG' AND down = 3 AND play_type IN ('run', 'pass') AND third_down_converted IS NOT NULL
),
defense AS (
    SELECT defteam AS team, 1 - AVG(converted) AS stopped, SUM(1 - converted) AS stops, COUNT(*) AS tries FROM tries GROUP BY defteam
)

SELECT o.posteam AS team, MAX(o.week) AS last_week, AVG(o.converted) AS converted, d.stopped, d.stops, d.tries
FROM tries o JOIN defense d ON d.team = o.posteam
GROUP BY o.posteam ORDER BY d.stopped DESC;
