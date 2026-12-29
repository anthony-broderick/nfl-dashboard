-- Goal: how much does a good start matter?
-- Result: one row per record after one, two and three games, with how often such teams made the playoffs. Since 1999

WITH sides AS (
    SELECT season, week, game_type, home_team AS team, home_score > away_score AS won, home_score < away_score AS lost FROM game_history WHERE home_score IS NOT NULL
    UNION ALL
    SELECT season, week, game_type, away_team, away_score > home_score, away_score < home_score FROM game_history WHERE home_score IS NOT NULL
),
numbered AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY season, team ORDER BY week) AS game,
           MAX(game_type <> 'REG') OVER (PARTITION BY season, team) AS playoffs
    FROM sides
    WHERE season IN (SELECT season FROM game_history WHERE game_type = 'SB' AND home_score IS NOT NULL)      -- finished seasons
),
starts AS (
    SELECT n.games, s.season, s.team, SUM(s.won) AS wins, SUM(s.lost) AS losses, MAX(s.playoffs) AS playoffs
    FROM (SELECT 1 AS games UNION SELECT 2 UNION SELECT 3) n JOIN numbered s ON s.game <= n.games
    GROUP BY n.games, s.season, s.team
)

SELECT wins || '-' || losses AS name, COUNT(*) || ' teams' AS note, AVG(playoffs) AS value
FROM starts WHERE wins + losses = games
GROUP BY games, wins ORDER BY value DESC;
