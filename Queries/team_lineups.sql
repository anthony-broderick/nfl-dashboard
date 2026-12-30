-- Goal: how many fantasy points would each team's own best lineup have scored last week?
-- Result: nine rows per team that played, in lineup order: QB, two RBs, two WRs, a TE, a flex (the best RB, WR or TE left), K and DEF
--
-- A spot nobody filled stays in with 0 points.
-- Needs the fantasy table (see fantasy_points.sql) and the def_scores table, which make_insights.py makes from def_results.sql

WITH spots (number, slot, pick) AS (
    VALUES (1, 'QB', 1), (2, 'RB', 1), (3, 'RB', 2), (4, 'WR', 1), (5, 'WR', 2), (6, 'TE', 1), (7, 'FLEX', 1), (8, 'K', 1), (9, 'DEF', 1)
),
last_defenses AS (
    SELECT * FROM def_scores WHERE week = (SELECT MAX(week) FROM def_scores)
),
scores AS (
    SELECT f.position, COALESCE(p.full_name, f.player) AS name, f.game_team AS team, f.points
    FROM fantasy f LEFT JOIN players p ON p.player_id = f.player_id
    WHERE f.week = (SELECT MAX(week) FROM def_scores)
    UNION ALL
    SELECT 'DEF', d.nick, s.team, s.actual FROM last_defenses s JOIN divisions d ON d.team = s.team
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY team, position ORDER BY points DESC, name) AS place FROM scores
),
slots AS (
    SELECT *, CASE WHEN place <= CASE WHEN position IN ('RB', 'WR') THEN 2 ELSE 1 END THEN position
                   WHEN position IN ('RB', 'WR', 'TE') THEN 'FLEX' END AS slot
    FROM ranked
),
chosen AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY team, slot ORDER BY points DESC, name) AS pick FROM slots WHERE slot IS NOT NULL
)

SELECT l.team, d.nick, s.slot, COALESCE(c.name, 'Nobody') AS name, COALESCE(c.points, 0) AS points, l.week
FROM last_defenses l JOIN divisions d ON d.team = l.team CROSS JOIN spots s
LEFT JOIN chosen c ON c.team = l.team AND c.slot = s.slot AND c.pick = s.pick
ORDER BY l.team, s.number;
