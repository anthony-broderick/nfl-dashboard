-- Goal: does each team win by running or by passing, on both sides of the ball?
-- Result: one row per team
--
-- EPA (expected points added) = how much each play helped the offense score

WITH snaps AS (
    SELECT posteam, defteam, week, epa,
           COALESCE(qb_dropback, 0) = 1 AS pass      -- sacks and scrambles started as passes
    FROM plays
    WHERE season_type = 'REG'
      AND play_type IN ('run', 'pass')
      AND epa IS NOT NULL
),
offense AS (
    SELECT posteam AS team, MAX(week) AS last_week,
           AVG(CASE WHEN pass THEN epa END) AS pass_epa,
           AVG(CASE WHEN NOT pass THEN epa END) AS run_epa
    FROM snaps GROUP BY posteam
),
defense AS (
    SELECT defteam AS team,
           AVG(CASE WHEN pass THEN epa END) AS pass_epa,
           AVG(CASE WHEN NOT pass THEN epa END) AS run_epa
    FROM snaps GROUP BY defteam
)

SELECT o.team, o.last_week,
       ROUND(o.pass_epa, 4) AS offense_pass,
       ROUND(o.run_epa, 4) AS offense_run,
       ROUND(-d.pass_epa, 4) AS defense_pass,      -- flipped, so higher is better for all four
       ROUND(-d.run_epa, 4) AS defense_run
FROM offense o
JOIN defense d ON d.team = o.team
ORDER BY o.pass_epa DESC;
