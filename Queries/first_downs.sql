-- Goal: who moves the chains the most often?
-- Result: the ten best per group: first downs per touch for backs, per target for receivers and tight ends
--
-- Only players with at least 5 touches or 4 targets per week of the season

WITH totals AS (
    SELECT CASE WHEN p.position = 'RB' THEN 'RB' ELSE 'WR' END AS position_group, p.team,
           substr(p.full_name, 1, 1) || '.' || p.last_name AS name,
           SUM(g.receiving_first_downs + CASE WHEN p.position = 'RB' THEN g.rushing_first_downs ELSE 0 END) AS first_downs,
           SUM(CASE WHEN p.position = 'RB' THEN g.carries + g.receptions ELSE g.targets END) AS chances,
           (SELECT MAX(week) FROM player_games) AS last_week
    FROM player_games g JOIN players p ON p.player_id = g.player_id
    WHERE p.position IN ('RB', 'WR', 'TE')
    GROUP BY p.player_id
),
ranked AS (
    SELECT *, first_downs * 1.0 / chances AS value,
           ROW_NUMBER() OVER (PARTITION BY position_group ORDER BY first_downs * 1.0 / chances DESC) AS place
    FROM totals WHERE chances >= last_week * CASE position_group WHEN 'RB' THEN 5 ELSE 4 END
)

SELECT position_group, team, name, first_downs || ' first downs' AS note, value, last_week
FROM ranked WHERE place <= 10 ORDER BY position_group, place;
