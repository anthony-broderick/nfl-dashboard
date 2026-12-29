-- Goal: which teams complete big passes, and which defenses give them up?
-- Result: one row per team
--
-- Big pass = a completion that gains 20 yards or more

WITH passes AS (
    SELECT posteam, defteam, week, COALESCE(passing_yards, 0) >= 20 AS big
    FROM plays
    WHERE season_type = 'REG' AND qb_dropback = 1 AND play_type = 'pass'
),
offense AS (
    SELECT posteam AS team, MAX(week) AS last_week, AVG(big) AS rate FROM passes GROUP BY posteam
),
defense AS (
    SELECT defteam AS team, AVG(big) AS rate FROM passes GROUP BY defteam
)

SELECT o.team, o.last_week,
       ROUND(o.rate, 4) AS made,
       ROUND(d.rate, 4) AS allowed
FROM offense o
JOIN defense d ON d.team = o.team
ORDER BY o.rate - d.rate DESC;
