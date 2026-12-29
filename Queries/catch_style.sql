-- Goal: who catches it deep, and who runs after the catch?
-- Result: the receivers and tight ends with the most catches this season
--
-- Catch distance is how far past the line the ball was caught: his yards minus the ones after the catch

WITH totals AS (
    SELECT g.position, g.player_id, g.player_name AS player, p.team, SUM(g.receptions) AS catches,
           SUM(g.receiving_yards - g.receiving_yards_after_catch) * 1.0 / SUM(g.receptions) AS catch_distance,
           SUM(g.receiving_yards_after_catch) * 1.0 / SUM(g.receptions) AS after_catch,
           (SELECT MAX(week) FROM player_games) AS last_week
    FROM skill_games g JOIN players p ON p.player_id = g.player_id
    WHERE g.season = (SELECT MAX(season) FROM skill_games) AND g.position IN ('WR', 'TE')
    GROUP BY g.position, g.player_id
    HAVING SUM(g.receptions) > 0
),
ranked AS (
    SELECT t.*, ROW_NUMBER() OVER (PARTITION BY position ORDER BY catches DESC, player_id) AS place FROM totals t
)

SELECT * FROM ranked
WHERE place <= CASE position WHEN 'TE' THEN 24 ELSE 30 END
ORDER BY position, place;
