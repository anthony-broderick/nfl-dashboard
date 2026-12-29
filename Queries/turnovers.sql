-- Goal: which teams take the ball away, and which ones give it away?
-- Result: one row per team

WITH lost AS (
    -- The team with the ball throws an interception
    SELECT game_id, posteam AS team FROM plays
    WHERE season_type = 'REG' AND interception = 1
    UNION ALL
    -- Either team can lose a fumble, for example on a return
    SELECT game_id, fumbled_1_team FROM plays
    WHERE season_type = 'REG' AND fumble_lost = 1 AND fumbled_1_team IS NOT NULL
),
team_games AS (
    SELECT DISTINCT game_id, week, posteam AS team, defteam AS opponent
    FROM plays
    WHERE season_type = 'REG' AND posteam IS NOT NULL AND defteam IS NOT NULL
),
counts AS (
    SELECT t.team, t.week,
           (SELECT COUNT(*) FROM lost l WHERE l.game_id = t.game_id AND l.team = t.team) AS giveaways,
           (SELECT COUNT(*) FROM lost l WHERE l.game_id = t.game_id AND l.team = t.opponent) AS takeaways
    FROM team_games t
)

SELECT team,
       MAX(week) AS last_week,
       ROUND(AVG(giveaways), 4) AS giveaways,
       ROUND(AVG(takeaways), 4) AS takeaways,
       SUM(takeaways) - SUM(giveaways) AS difference
FROM counts
GROUP BY team
ORDER BY difference DESC, team;
