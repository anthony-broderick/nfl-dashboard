-- Goal: which teams are good on offense, on defense, or on both?
-- Result: one row per team
--
-- EPA (expected points added) = how much each play helped the offense score

WITH snaps AS (
    SELECT posteam, defteam, week, epa
    FROM plays
    WHERE season_type = 'REG'
      AND play_type IN ('run', 'pass')
      AND epa IS NOT NULL
),
offense AS (
    SELECT posteam AS team, MAX(week) AS last_week, AVG(epa) AS epa
    FROM snaps GROUP BY posteam
),
defense AS (
    SELECT defteam AS team, AVG(epa) AS epa
    FROM snaps GROUP BY defteam
)

SELECT o.team, o.last_week,
       ROUND(o.epa, 4) AS offense_epa,
       ROUND(-d.epa, 4) AS defense_epa      -- flipped, so higher is better for both
FROM offense o
JOIN defense d ON d.team = o.team
ORDER BY o.epa - d.epa DESC;
