-- Goal: on 4th down, how often do teams go for it, punt or kick a field goal?
-- Result: one row per field position (steps of 10 yards) and distance to go

SELECT 9 - (yardline_100 - 1) / 10 AS field_zone,      -- 0 = by their own goal line, 9 = by the opponent's
       CASE WHEN ydstogo = 1 THEN 0
            WHEN ydstogo <= 3 THEN 1
            WHEN ydstogo <= 6 THEN 2
            WHEN ydstogo <= 10 THEN 3
            ELSE 4 END AS distance,                    -- 1, 2-3, 4-6, 7-10, 11+ yards to go
       (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week,
       COUNT(*) AS plays,
       ROUND(AVG(play_type IN ('run', 'pass')), 4) AS go_rate,
       ROUND(AVG(play_type = 'punt'), 4) AS punt_rate,
       ROUND(AVG(play_type = 'field_goal'), 4) AS field_goal_rate
FROM plays
WHERE season_type = 'REG'
  AND down = 4
  AND play_type IN ('run', 'pass', 'punt', 'field_goal')      -- leaves out penalties and kneels
GROUP BY field_zone, distance
HAVING COUNT(*) >= 10                                  -- too few plays to mean anything
ORDER BY field_zone, distance;
