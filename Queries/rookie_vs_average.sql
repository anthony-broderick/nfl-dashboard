-- Goal: how do the best rookies compare with the average player at their position?
-- Result: one row per rookie and stat, the best five for each stat
--
-- Needs the player_snaps table, which make_insights.py makes from player_snaps.sql.
-- Average = everyone at the position with at least 4 games and a quarter of the snaps in them.

WITH per_game AS (
    SELECT p.player, p.team, p.position, p.rookie, p.last_week, p.games,
           SUM(g.passing_yards) * 1.0 / p.games AS passing_yards,
           SUM(g.rushing_yards + g.receiving_yards) * 1.0 / p.games AS total_yards,
           SUM(g.receiving_yards) * 1.0 / p.games AS receiving_yards,
           SUM(g.def_qb_hits) * 1.0 / p.games AS qb_hits,
           SUM(g.def_tackles_solo + g.def_tackles_with_assist + g.def_tackle_assists) * 1.0 / p.games AS tackles,
           SUM(g.def_pass_defended) * 1.0 / p.games AS passes_broken_up
    FROM player_snaps p
    JOIN player_games g ON g.player_id = p.player_id
    WHERE p.games >= 4 AND p.game_share >= 0.25
    GROUP BY p.player_id
),
-- one row per player and stat, so every stat can be ranked the same way
stats AS (
    SELECT 'qb_passing' AS stat, passing_yards AS value, * FROM per_game WHERE position = 'QB'
    UNION ALL SELECT 'rb_total', total_yards, * FROM per_game WHERE position = 'RB'
    UNION ALL SELECT 'wr_receiving', receiving_yards, * FROM per_game WHERE position = 'WR'
    UNION ALL SELECT 'te_receiving', receiving_yards, * FROM per_game WHERE position = 'TE'
    UNION ALL SELECT 'dl_qb_hits', qb_hits, * FROM per_game WHERE position = 'DL'
    UNION ALL SELECT 'lb_tackles', tackles, * FROM per_game WHERE position = 'LB'
    UNION ALL SELECT 'db_tackles', tackles, * FROM per_game WHERE position = 'DB'
    UNION ALL SELECT 'db_passes', passes_broken_up, * FROM per_game WHERE position = 'DB'
),
compared AS (
    SELECT stat, player, team, rookie, last_week, value,
           AVG(value) OVER (PARTITION BY stat) AS average,
           ROW_NUMBER() OVER (PARTITION BY stat, rookie ORDER BY value DESC, player) AS place
    FROM stats
)

SELECT stat, player, team, last_week,
       ROUND(value, 2) AS value,
       ROUND(average, 2) AS average
FROM compared
WHERE rookie = 1 AND place <= 5
ORDER BY stat, place;
