-- Goal: does it help to get the ball first?
-- Result: two rows: how often the team that gets the ball first wins this season, and the team that kicks off

WITH firsts AS (
    SELECT game_id, posteam AS team, MIN(play_id) AS first_play FROM plays
    WHERE season_type = 'REG' AND play_type IN ('run', 'pass') GROUP BY game_id      -- SQLite takes the team from the MIN row
),
results AS (
    SELECT CASE WHEN g.home_score = g.away_score THEN 0.5 ELSE (g.home_score > g.away_score) = (f.team = g.home_team) END AS won
    FROM firsts f JOIN games g ON g.game_id = f.game_id WHERE g.home_score IS NOT NULL
)

SELECT 'Got the ball first' AS name, COUNT(*) || ' games' AS note, AVG(won) AS value FROM results HAVING COUNT(*) > 0
UNION ALL
SELECT 'Kicked off first', COUNT(*) || ' games', 1 - AVG(won) FROM results HAVING COUNT(*) > 0;
