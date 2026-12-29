-- Goal: do long drives pay off?
-- Result: one row per length, with how often a drive ends in points this season

WITH drives AS (
    SELECT game_id, fixed_drive, MAX(fixed_drive_result) AS result, SUM(play_type IN ('run', 'pass')) AS plays
    FROM plays WHERE season_type = 'REG' AND posteam IS NOT NULL GROUP BY game_id, fixed_drive
)

SELECT CASE WHEN plays <= 3 THEN '1 to 3 plays' WHEN plays <= 6 THEN '4 to 6 plays' WHEN plays <= 9 THEN '7 to 9 plays'
            WHEN plays <= 12 THEN '10 to 12 plays' ELSE '13 or more' END AS name,
       COUNT(*) || ' drives, ' || SUM(result = 'Touchdown') || ' TDs' AS note, AVG(result IN ('Touchdown', 'Field goal')) AS value
FROM drives WHERE plays > 0 AND result <> 'End of half'
GROUP BY 1 ORDER BY MIN(plays);
