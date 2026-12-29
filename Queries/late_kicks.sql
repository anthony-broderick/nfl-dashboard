-- Goal: who gets the kicks with the game on the line?
-- Result: the ten kickers with the most field goals made late this season
--
-- Late = the last two minutes of the 4th quarter or overtime, with the teams within 3 points before the kick

WITH tries AS (
    SELECT k.kicker_player_id, k.kicker_player_name, k.posteam, k.week, k.field_goal_result = 'made' AS made, k.kick_distance
    FROM kicks k JOIN plays p ON p.game_id = k.game_id AND p.play_id = k.play_id
    WHERE k.field_goal_result IS NOT NULL
      AND (p.qtr >= 5 OR (p.qtr = 4 AND p.game_seconds_remaining <= 120))
      -- the score in the row is after the kick, so take a made one back off
      AND ABS((p.total_home_score - p.total_away_score)
              - CASE WHEN k.field_goal_result <> 'made' THEN 0 WHEN p.posteam = p.home_team THEN 3 ELSE -3 END) <= 3
)

SELECT posteam AS team, kicker_player_name AS name,
       'on ' || COUNT(*) || CASE WHEN COUNT(*) = 1 THEN ' try' ELSE ' tries' END AS note, SUM(made) AS value, MAX(week) AS his_last_week,
       (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM tries GROUP BY kicker_player_id HAVING SUM(made) > 0
ORDER BY value DESC, COUNT(*), MAX(kick_distance * made) DESC LIMIT 10;
