-- Goal: at what age do players score the most?
-- Result: one row per position and age, with fantasy points per game this season
--
-- Age on September 1. Needs the fantasy table (see fantasy_points.sql)

WITH aged AS (
    SELECT f.position, f.points, f.player_id,
           (SELECT MAX(season) FROM games) - CAST(substr(p.birth_date, 1, 4) AS INTEGER) - (substr(p.birth_date, 6) > '09-01') AS age
    FROM fantasy f JOIN players p ON p.player_id = f.player_id
    WHERE f.position <> 'K' AND p.birth_date IS NOT NULL
),
grouped AS (
    SELECT *, CASE WHEN age <= 22 THEN 22 WHEN age >= 31 THEN CASE WHEN position = 'QB' AND age >= 35 THEN 35 ELSE 31 END
                   ELSE age - (age + 1) % 2 END AS youngest FROM aged
)

SELECT position,
       CASE WHEN youngest = 22 THEN '22 or younger' WHEN youngest = 35 THEN '35 or older'
            WHEN youngest = 31 AND position <> 'QB' THEN '31 or older' WHEN youngest = 31 THEN '31 to 34'
            ELSE youngest || ' and ' || (youngest + 1) END AS name,
       COUNT(DISTINCT player_id) || ' players' AS note, AVG(points) AS value,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM grouped GROUP BY position, youngest HAVING COUNT(DISTINCT player_id) >= 3
ORDER BY position, youngest;
