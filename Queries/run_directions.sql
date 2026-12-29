-- Goal: where does each team run well, and where can you run on it?
-- Result: two rows per team (its offense, and what its defense allows), with yards per carry by direction

WITH runs AS (
    SELECT posteam, defteam, week, yards_gained AS yards,
           CASE WHEN run_location = 'middle' THEN 'middle' ELSE run_location || ' ' || run_gap END AS direction
    FROM plays
    WHERE season_type = 'REG' AND play_type = 'run' AND run_location IS NOT NULL
),
sides AS (
    SELECT 'offense' AS side, posteam AS team, * FROM runs
    UNION ALL
    SELECT 'defense', defteam, * FROM runs
)

SELECT side, team, MAX(week) AS last_week,
       AVG(CASE WHEN direction = 'left end' THEN yards END) AS left_end,
       AVG(CASE WHEN direction = 'left tackle' THEN yards END) AS left_tackle,
       AVG(CASE WHEN direction = 'left guard' THEN yards END) AS left_guard,
       AVG(CASE WHEN direction = 'middle' THEN yards END) AS middle,
       AVG(CASE WHEN direction = 'right guard' THEN yards END) AS right_guard,
       AVG(CASE WHEN direction = 'right tackle' THEN yards END) AS right_tackle,
       AVG(CASE WHEN direction = 'right end' THEN yards END) AS right_end,
       AVG(yards) AS average
FROM sides GROUP BY side, team ORDER BY side, average DESC;
