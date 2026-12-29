-- Goal: how has each defender's season gone, in coverage, tackling and rushing the passer?
-- Result: one row per defender
--
-- Needs the defender_games table, which make_insights.py makes from defender_games.sql

SELECT player, team, position_group,
       (SELECT MAX(week) FROM defender_games) AS last_week,
       SUM(targets) AS targets,
       SUM(yards_allowed) * 1.0 / NULLIF(SUM(targets), 0) AS yards_per_target,
       SUM(broken_up) AS broken_up,
       SUM(interceptions) AS interceptions,
       SUM(tackles) AS tackles,
       SUM(missed_tackles) AS missed_tackles,
       SUM(pressures) AS pressures,
       SUM(sacks) AS sacks,
       SUM(qb_hits) AS qb_hits,
       SUM(tackles_for_loss) AS tackles_for_loss
FROM defender_games
GROUP BY player_id
ORDER BY player;
