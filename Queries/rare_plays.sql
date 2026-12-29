-- Goal: which plays almost never happen?
-- Result: one row per kind of rare play that happened this season, rarest first, with the newest one

WITH events AS (
    SELECT p.*, r.full_name FROM plays p LEFT JOIN players r ON r.player_id = COALESCE(p.td_player_id, p.receiver_player_id, p.rusher_player_id)
    WHERE p.season_type = 'REG'
),
rare AS (
    SELECT 'Safety' AS name, game_id, week, defteam AS team FROM events WHERE safety = 1
    UNION ALL SELECT 'Blocked punt', game_id, week, defteam FROM events WHERE punt_blocked = 1
    UNION ALL SELECT 'Blocked field goal', game_id, week, defteam FROM events WHERE field_goal_result = 'blocked'
    UNION ALL SELECT 'Blocked extra point', game_id, week, defteam FROM events WHERE extra_point_result = 'blocked'
    UNION ALL SELECT 'Two points for the defense', game_id, week, defteam FROM events WHERE defensive_two_point_conv = 1
    UNION ALL SELECT '60+ yard field goal', game_id, week, posteam FROM events WHERE field_goal_result = 'made' AND kick_distance >= 60
    UNION ALL SELECT 'Punt return TD', game_id, week, td_team FROM events WHERE play_type = 'punt' AND touchdown = 1 AND td_team <> posteam
    UNION ALL SELECT 'Kickoff return TD', game_id, week, td_team FROM events WHERE play_type = 'kickoff' AND touchdown = 1
    UNION ALL SELECT '80+ yard gain', game_id, week, posteam FROM events WHERE play_type IN ('run', 'pass') AND yards_gained >= 80
    UNION ALL SELECT 'Tie game', game_id, week, home_team FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score = away_score
)

SELECT name, 'last: ' || team || ', Week ' || MAX(week) AS note, COUNT(*) AS value FROM rare GROUP BY name ORDER BY value, name LIMIT 10;
