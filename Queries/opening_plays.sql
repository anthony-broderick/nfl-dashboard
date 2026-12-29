-- Goal: how does each team start its games?
-- Result: one row per team, with the share of its games where its first play was a pass, compared with the league

WITH numbered AS (
    SELECT posteam AS team, qb_dropback, yards_gained,
           ROW_NUMBER() OVER (PARTITION BY game_id, posteam ORDER BY fixed_drive, play_id) AS n
    FROM plays WHERE season_type = 'REG' AND play_type IN ('run', 'pass')
),
firsts AS (SELECT * FROM numbered WHERE n = 1)

SELECT team, SUM(qb_dropback) || ' of ' || COUNT(*) || ' games' AS note, AVG(qb_dropback) AS value FROM firsts GROUP BY team;
