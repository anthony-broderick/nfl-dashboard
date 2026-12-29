-- Goal: how did the wildest game of the newest week swing back and forth?
-- Result: one row per play of that game, in order. Wildest = the winner's chance to win fell the lowest

WITH newest AS (
    SELECT p.game_id, g.week, g.game_type, g.home_team, g.away_team, g.home_score, g.away_score,
           MIN(CASE WHEN g.home_score > g.away_score THEN p.home_wp ELSE 1 - p.home_wp END) AS low
    FROM plays p
    JOIN games g ON g.game_id = p.game_id
    WHERE g.home_score <> g.away_score AND p.home_wp IS NOT NULL
      AND g.week = (SELECT MAX(week) FROM plays)
    GROUP BY p.game_id
    ORDER BY low
    LIMIT 1
)

SELECT n.*, p.home_wp,
       -- the clock counts down, and starts over in overtime
       CASE WHEN p.qtr <= 4 THEN 3600 - p.game_seconds_remaining
            ELSE 3600 + (SELECT MAX(o.game_seconds_remaining) FROM plays o WHERE o.game_id = p.game_id AND o.qtr > 4)
                 - p.game_seconds_remaining END / 60.0 AS minute
FROM newest n
JOIN plays p ON p.game_id = n.game_id
WHERE p.home_wp IS NOT NULL AND p.game_seconds_remaining IS NOT NULL
ORDER BY minute, p.play_id;
