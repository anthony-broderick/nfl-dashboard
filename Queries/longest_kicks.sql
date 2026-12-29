-- Goal: what were the longest field goals this season?
-- Result: the ten longest ones made

SELECT k.posteam AS team, k.kicker_player_name AS name,
       'vs. ' || CASE WHEN g.home_team = k.posteam THEN g.away_team ELSE g.home_team END || ', Week ' || k.week AS note,
       k.kick_distance AS value, (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM kicks k JOIN games g ON g.game_id = k.game_id
WHERE k.season = (SELECT MAX(season) FROM kicks) AND k.field_goal_result = 'made'
ORDER BY k.kick_distance DESC, k.week DESC LIMIT 10;
