-- Goal: which offenses reach the red zone, and which ones finish with a touchdown?
-- Result: one row per team

-- One row per drive: did it have a play inside the 20, and did the offense score a touchdown?
WITH drives AS (
    SELECT game_id, week, posteam, fixed_drive,
           MAX(down IS NOT NULL AND yardline_100 <= 20) AS red_zone,
           MAX(touchdown = 1 AND td_team = posteam AND play_type IN ('run', 'pass')) AS td
    FROM plays
    WHERE season_type = 'REG' AND posteam IS NOT NULL
    GROUP BY game_id, week, posteam, fixed_drive
)

SELECT posteam AS team,
       MAX(week) AS last_week,
       ROUND(SUM(red_zone) * 1.0 / COUNT(DISTINCT game_id), 4) AS trips_per_game,
       ROUND(SUM(red_zone * td) * 1.0 / SUM(red_zone), 4) AS td_rate
FROM drives
GROUP BY posteam
ORDER BY trips_per_game DESC;
