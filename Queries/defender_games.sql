-- Goal: what did every defender do each week, and how good was it?
-- Result: one row per defender per game this season
--
-- make_insights.py saves this as a temporary table, and the other defender queries start from it.
-- Groups: PR = pass rusher, LB = linebacker, CB = cornerback, S = safety. Rosters call many pass rushers
-- linebackers, so a linebacker with at least as many pressures as throws his way counts as a pass rusher.
-- Score, so each group can be ranked:
--   PR: 1 per pressure, and 1 more if it was a sack
--   CB: 3 per interception, 1 per pass broken up, -2 per touchdown allowed
--   LB and S: 1 per tackle, 2 per sack, tackle for loss or pass broken up, 4 per interception, -1 per missed tackle

WITH games_played AS (
    SELECT p.player_id,
           substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
           p.team, p.position, p.depth_position, d.week,
           d.def_targets AS targets, d.def_yards_allowed AS yards_allowed,
           d.def_receiving_td_allowed AS tds_allowed, d.def_pressures AS pressures,
           d.def_tackles_combined AS tackles, d.def_missed_tackles AS missed_tackles,
           COALESCE(g.def_sacks, 0) AS sacks, COALESCE(g.def_qb_hits, 0) AS qb_hits,
           COALESCE(g.def_tackles_for_loss, 0) AS tackles_for_loss,
           COALESCE(g.def_interceptions, 0) AS interceptions, COALESCE(g.def_pass_defended, 0) AS broken_up,
           SUM(d.def_pressures) OVER (PARTITION BY p.player_id) AS season_pressures,
           SUM(d.def_targets) OVER (PARTITION BY p.player_id) AS season_targets
    FROM pfr_defense d
    JOIN players p ON p.pfr_id = d.pfr_player_id
    LEFT JOIN player_games g ON g.player_id = p.player_id AND g.week = d.week
    WHERE p.position IN ('DL', 'LB', 'DB')
),
grouped AS (
    SELECT *,
           CASE WHEN position = 'DL' OR (position = 'LB' AND season_pressures >= season_targets) THEN 'PR'
                WHEN position = 'LB' THEN 'LB'
                WHEN depth_position = 'CB' THEN 'CB'
                ELSE 'S' END AS position_group
    FROM games_played
)

SELECT *,
       CASE position_group
            WHEN 'PR' THEN pressures + sacks
            WHEN 'CB' THEN 3 * interceptions + broken_up - 2 * tds_allowed
            ELSE tackles + 2 * (sacks + tackles_for_loss + broken_up) + 4 * interceptions - missed_tackles
       END AS score
FROM grouped;
