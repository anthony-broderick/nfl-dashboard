-- Goal: which teams go for it on 4th down, and where on the field?
-- Result: one row per team, the one that goes for it most often first

WITH fourth_downs AS (
    SELECT posteam, week, yardline_100, ydstogo, play_type IN ('run', 'pass') AS go
    FROM plays
    WHERE season_type = 'REG'
      AND down = 4
      AND play_type IN ('run', 'pass', 'punt', 'field_goal')      -- leaves out penalties and kneels
)

SELECT posteam AS team,
       MAX(week) AS last_week,
       ROUND(AVG(go), 4) AS anywhere,
       ROUND(AVG(CASE WHEN yardline_100 > 60 THEN go END), 4) AS own_side,
       ROUND(AVG(CASE WHEN yardline_100 BETWEEN 41 AND 60 THEN go END), 4) AS midfield,
       ROUND(AVG(CASE WHEN yardline_100 BETWEEN 21 AND 40 THEN go END), 4) AS field_goal_range,
       ROUND(AVG(CASE WHEN yardline_100 <= 20 THEN go END), 4) AS red_zone,
       ROUND(AVG(CASE WHEN ydstogo <= 2 THEN go END), 4) AS short_yardage
FROM fourth_downs
GROUP BY posteam
ORDER BY anywhere DESC, team;
