-- Goal: which teams kick the most field goals?
-- Result: the ten teams with the most tries per game this season

SELECT posteam AS team, posteam AS name,
       SUM(field_goal_result = 'made') || ' of ' || SUM(field_goal_result IS NOT NULL) || ' made' AS note,
       SUM(field_goal_result IS NOT NULL) * 1.0 / COUNT(DISTINCT game_id) AS value,
       (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM plays WHERE season_type = 'REG' AND posteam IS NOT NULL
GROUP BY posteam ORDER BY value DESC LIMIT 10;
