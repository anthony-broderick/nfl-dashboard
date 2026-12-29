-- Goal: who catches everything, and who does the most with his throws?
-- Result: one row per busy receiver and tight end this season, most targets first
--
-- Drops come from Pro Football Reference. Air yards = how far past the line his throws went, caught or not

WITH drops AS (
    SELECT p.player_id, SUM(r.receiving_drop) AS drops FROM pfr_receiving r JOIN players p ON p.pfr_id = r.pfr_player_id GROUP BY p.player_id
),
totals AS (
    SELECT p.position, p.player_id, substr(p.full_name, 1, 1) || '.' || p.last_name AS player, p.team,
           SUM(g.targets) AS targets, SUM(g.receptions) * 1.0 / SUM(g.targets) AS catch_rate,
           d.drops * 1.0 / SUM(g.targets) AS drop_rate,
           SUM(g.receiving_air_yards) AS air_yards, SUM(g.receiving_yards) AS yards,
           SUM(g.receiving_first_downs) AS first_downs,
           (SELECT MAX(week) FROM player_games) AS last_week
    FROM player_games g JOIN players p ON p.player_id = g.player_id LEFT JOIN drops d ON d.player_id = p.player_id
    WHERE p.position IN ('WR', 'TE')
    GROUP BY p.player_id HAVING SUM(g.targets) > 0
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY targets DESC, player_id) AS place FROM totals
)

SELECT * FROM ranked WHERE place <= CASE position WHEN 'TE' THEN 24 ELSE 30 END ORDER BY position, place;
