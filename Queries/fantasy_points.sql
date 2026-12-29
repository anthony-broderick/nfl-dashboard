-- Goal: how many fantasy points did every player score each week?
-- Result: one row per quarterback, running back, receiver, tight end and kicker per game this season
--
-- make_insights.py saves this as a temporary table (fantasy), and the other fantasy queries start from it.
-- Scoring: a full point per catch. The quarterback part must match qb_results.sql, and kickers k_results.sql

SELECT g.player_id,
       substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
       p.position,
       p.team,                          -- his team now
       g.team AS game_team,             -- his team that week
       g.opponent_team AS opponent,
       g.week, g.game_id, p.rookie,
       g.passing_yards + g.rushing_yards + g.receiving_yards AS yards,
       g.passing_tds + g.rushing_tds + g.receiving_tds + g.special_teams_tds AS tds,
       ROUND(g.passing_yards * 0.04 + g.passing_tds * 4 - g.passing_interceptions
             + (g.rushing_yards + g.receiving_yards) * 0.1
             + (g.rushing_tds + g.receiving_tds + g.special_teams_tds) * 6
             + g.receptions
             + (g.passing_2pt_conversions + g.rushing_2pt_conversions + g.receiving_2pt_conversions) * 2
             - (g.sack_fumbles_lost + g.rushing_fumbles_lost + g.receiving_fumbles_lost) * 2, 1) AS points
FROM player_games g
JOIN players p ON p.player_id = g.player_id
WHERE p.position IN ('QB', 'RB', 'WR', 'TE')
  AND g.passing_yards IS NOT NULL
  -- leave out weeks where he only played on special teams
  AND (g.carries > 0 OR g.targets > 0 OR g.passing_yards <> 0 OR g.passing_interceptions > 0
       OR g.sack_fumbles_lost > 0 OR g.special_teams_tds > 0
       OR g.passing_2pt_conversions + g.rushing_2pt_conversions + g.receiving_2pt_conversions > 0)

UNION ALL

SELECT k.kicker_player_id, k.kicker_player_name, 'K', k.posteam, k.posteam,
       CASE WHEN g.home_team = k.posteam THEN g.away_team ELSE g.home_team END,
       k.week, k.game_id, 0, 0, 0,
       SUM(CASE WHEN k.extra_point_result = 'good' THEN 1
                WHEN k.field_goal_result = 'made' AND k.kick_distance >= 50 THEN 5
                WHEN k.field_goal_result = 'made' AND k.kick_distance >= 40 THEN 4
                WHEN k.field_goal_result = 'made' THEN 3
                ELSE 0 END)
FROM kicks k
JOIN games g ON g.game_id = k.game_id
WHERE k.season = (SELECT MAX(season) FROM games)
GROUP BY k.game_id, k.kicker_player_id;
