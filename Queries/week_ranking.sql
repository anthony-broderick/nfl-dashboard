-- Goal: which weeks had the most fantasy points?
-- Result: one row per finished week, highest first, with the fantasy points per team in total and at each position, and the week's top scorer
--
-- Per team, because teams on bye don't play. Needs the fantasy table (see fantasy_points.sql) and the def_scores table,
-- which make_insights.py makes from def_results.sql

WITH scores AS (
    SELECT week, game_team AS team, position, points FROM fantasy WHERE week IN (SELECT week FROM def_scores)
    UNION ALL
    SELECT week, team, 'DEF', actual FROM def_scores
),
stars AS (
    SELECT f.week, f.game_team AS team, p.last_name, f.points, ROW_NUMBER() OVER (PARTITION BY f.week ORDER BY f.points DESC, p.full_name) AS place
    FROM fantasy f JOIN players p ON p.player_id = f.player_id
),
weeks AS (
    SELECT week, SUM(points) / COUNT(DISTINCT team) AS value,
           SUM(CASE WHEN position = 'QB' THEN points ELSE 0 END) / COUNT(DISTINCT team) AS qb,
           SUM(CASE WHEN position = 'RB' THEN points ELSE 0 END) / COUNT(DISTINCT team) AS rb,
           SUM(CASE WHEN position = 'WR' THEN points ELSE 0 END) / COUNT(DISTINCT team) AS wr,
           SUM(CASE WHEN position = 'TE' THEN points ELSE 0 END) / COUNT(DISTINCT team) AS te,
           SUM(CASE WHEN position = 'K' THEN points ELSE 0 END) * 1.0 / COUNT(DISTINCT team) AS k,
           SUM(CASE WHEN position = 'DEF' THEN points ELSE 0 END) * 1.0 / COUNT(DISTINCT team) AS def
    FROM scores GROUP BY week
)

SELECT w.*, s.team, s.last_name AS star, s.points AS star_points, ROW_NUMBER() OVER (ORDER BY w.value DESC, w.week) AS place,
       (SELECT MAX(week) FROM weeks) AS last_week
FROM weeks w JOIN stars s ON s.week = w.week AND s.place = 1
ORDER BY place;
