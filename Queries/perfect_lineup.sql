-- Goal: which lineup would have scored the most fantasy points each week?
-- Result: nine rows per finished week, newest week first, in lineup order: QB, two RBs, two WRs, a TE, a flex (the best RB, WR or TE left), K and DEF
--
-- Needs the fantasy table (see fantasy_points.sql) and the def_scores table, which make_insights.py makes from def_results.sql

WITH scores AS (
    SELECT f.position, COALESCE(p.full_name, f.player) AS name, f.game_team AS team, f.points, f.week
    FROM fantasy f LEFT JOIN players p ON p.player_id = f.player_id
    UNION ALL
    SELECT 'DEF', d.nick, s.team, s.actual, s.week FROM def_scores s JOIN divisions d ON d.team = s.team
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY week, position ORDER BY points DESC, name) AS place
    FROM scores WHERE week IN (SELECT week FROM def_scores)
),
slots AS (
    SELECT *, CASE WHEN place <= CASE WHEN position IN ('RB', 'WR') THEN 2 ELSE 1 END THEN position
                   WHEN position IN ('RB', 'WR', 'TE') THEN 'FLEX' END AS slot
    FROM ranked
),
chosen AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY week, slot ORDER BY points DESC, name) AS pick FROM slots WHERE slot IS NOT NULL
)

SELECT slot, name, team, points, week, (SELECT MAX(week) FROM def_scores) AS last_week FROM chosen
WHERE pick <= CASE WHEN slot IN ('RB', 'WR') THEN 2 ELSE 1 END
ORDER BY week DESC, INSTR('QB RB WR TE FLEX K DEF', slot), pick;
