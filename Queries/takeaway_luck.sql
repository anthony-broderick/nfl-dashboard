-- Goal: which defenses earn their takeaways, and which ones get lucky bounces?
-- Result: one row per team. fumble_luck = the share of the other team's fumbles it got back. About half is normal

SELECT defteam AS team, MAX(week) AS last_week,
       SUM(interception) * 1.0 / COUNT(DISTINCT game_id) AS interceptions,
       SUM(fumbled_1_team = posteam AND fumble_recovery_1_team = defteam) * 1.0
         / SUM(fumbled_1_team = posteam AND fumble_recovery_1_team IS NOT NULL) AS fumble_luck
FROM plays
WHERE season_type = 'REG' AND defteam IS NOT NULL
GROUP BY defteam
HAVING SUM(fumbled_1_team = posteam AND fumble_recovery_1_team IS NOT NULL) > 0;
