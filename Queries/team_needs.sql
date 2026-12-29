-- Goal: what does each team need most?
-- Result: one row per team with its place at each job this season, 1 is the best. The bigger the number, the bigger the need
--
-- QB: points added per dropback. RB, WR, TE: fantasy points per game. Line: sacks and hits allowed per dropback.
-- Pass rush: sacks and hits per dropback. Run defense and coverage: points added allowed. Needs the fantasy table

WITH offense AS (
    SELECT posteam AS team, AVG(CASE WHEN qb_dropback = 1 THEN qb_epa END) AS qb,
           AVG(CASE WHEN qb_dropback = 1 THEN MAX(COALESCE(sack, 0), COALESCE(qb_hit, 0)) END) AS line
    FROM (SELECT posteam, qb_dropback, qb_epa, sack, qb_hit FROM plays WHERE season_type = 'REG' AND posteam IS NOT NULL)
    GROUP BY posteam
),
defense AS (
    SELECT defteam AS team, AVG(CASE WHEN qb_dropback = 1 THEN (COALESCE(sack, 0) = 1 OR COALESCE(qb_hit, 0) = 1) END) AS rush,
           AVG(CASE WHEN play_type = 'run' THEN epa END) AS run_defense,
           AVG(CASE WHEN qb_dropback = 1 AND COALESCE(sack, 0) = 0 THEN epa END) AS coverage
    FROM plays WHERE season_type = 'REG' AND defteam IS NOT NULL GROUP BY defteam
),
skill AS (
    SELECT game_team AS team, SUM(CASE WHEN position = 'RB' THEN points ELSE 0 END) AS rb,
           SUM(CASE WHEN position = 'WR' THEN points ELSE 0 END) AS wr, SUM(CASE WHEN position = 'TE' THEN points ELSE 0 END) AS te
    FROM fantasy GROUP BY game_team
)

SELECT o.team, v.division, (SELECT MAX(week) FROM fantasy) AS last_week, (SELECT MAX(season) FROM plays) AS season,
       RANK() OVER (ORDER BY o.qb DESC) AS qb, RANK() OVER (ORDER BY s.rb DESC) AS rb, RANK() OVER (ORDER BY s.wr DESC) AS wr,
       RANK() OVER (ORDER BY s.te DESC) AS te, RANK() OVER (ORDER BY o.line) AS line, RANK() OVER (ORDER BY d.rush DESC) AS rush,
       RANK() OVER (ORDER BY d.run_defense) AS run_defense, RANK() OVER (ORDER BY d.coverage) AS coverage
FROM offense o JOIN defense d ON d.team = o.team JOIN skill s ON s.team = o.team JOIN divisions v ON v.team = o.team
ORDER BY v.division, o.team;
