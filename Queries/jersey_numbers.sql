-- Goal: which jersey number scores the most touchdowns?
-- Result: the ten best numbers. Counts runs, catches, returns and defense, not touchdown passes

WITH totals AS (
    SELECT p.jersey_number, substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
           SUM(g.rushing_tds + g.receiving_tds + g.special_teams_tds + g.def_tds) AS tds
    FROM player_games g
    JOIN players p ON p.player_id = g.player_id
    WHERE p.jersey_number IS NOT NULL
    GROUP BY p.player_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY jersey_number ORDER BY tds DESC, player) AS place
    FROM totals
    WHERE tds > 0
)

SELECT 'No. ' || jersey_number AS name,
       SUM(tds) AS value,
       COUNT(*) || ' scorers, led by ' || MAX(CASE WHEN place = 1 THEN player || ' (' || tds || ')' END) AS note,
       (SELECT MAX(week) FROM player_games) AS last_week
FROM ranked
GROUP BY jersey_number
ORDER BY value DESC, jersey_number
LIMIT 10;
