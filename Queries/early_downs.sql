-- Goal: does passing on 1st and 2nd down pay off?
-- Result: one row per team
--
-- Leaves out blowouts and the last two minutes of each half, when the score and the clock decide the call

SELECT posteam AS team, MAX(week) AS last_week,
       AVG(COALESCE(qb_dropback, 0)) AS pass_rate,
       AVG(epa) AS points_added
FROM plays
WHERE season_type = 'REG' AND down IN (1, 2) AND play_type IN ('run', 'pass')
  AND home_wp BETWEEN 0.1 AND 0.9
  AND NOT (qtr IN (2, 4) AND (game_seconds_remaining - CASE WHEN qtr = 2 THEN 1800 ELSE 0 END) <= 120)
GROUP BY posteam;
