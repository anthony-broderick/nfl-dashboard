-- Goal: how hard is each 3rd down?
-- Result: one row per distance, with how often the league gets the first down this season

SELECT CASE WHEN ydstogo >= 11 THEN '11 or more' WHEN ydstogo >= 9 THEN '9 or 10 yards' WHEN ydstogo >= 7 THEN '7 or 8 yards'
            WHEN ydstogo >= 5 THEN '5 or 6 yards' WHEN ydstogo >= 3 THEN '3 or 4 yards'
            WHEN ydstogo = 2 THEN '2 yards' ELSE '1 yard' END AS name,
       COUNT(*) || ' tries' AS note, AVG(third_down_converted) AS value, MAX(week) AS last_week
FROM plays
WHERE season_type = 'REG' AND down = 3 AND play_type IN ('run', 'pass')
GROUP BY name ORDER BY MIN(ydstogo);
