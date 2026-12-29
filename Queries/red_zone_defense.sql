-- Goal: which defenses hold up near their own end zone?
-- Result: the ten defenses that let the fewest red zone trips become touchdowns, best first

WITH drives AS (
    SELECT game_id, defteam AS team, fixed_drive, MAX(week) AS week,
           MAX(touchdown = 1 AND td_team = posteam) AS td
    FROM plays
    WHERE season_type = 'REG' AND posteam IS NOT NULL
    GROUP BY game_id, defteam, fixed_drive
    HAVING MAX(down IS NOT NULL AND yardline_100 <= 20) = 1
)

SELECT team, team AS name, SUM(td) || ' TDs on ' || COUNT(*) || ' trips' AS note, AVG(td) AS value,
       (SELECT MAX(week) FROM drives) AS last_week
FROM drives GROUP BY team ORDER BY value, COUNT(*) DESC LIMIT 10;
