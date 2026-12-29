-- Goal: how does each running back get his work, and does he need his blockers?
-- Result: one row for each of the 32 running backs with the most carries

WITH work AS (
    SELECT player_id, COUNT(*) AS games, SUM(carries) AS carries, SUM(targets) AS targets
    FROM player_games
    WHERE carries + targets > 0
    GROUP BY player_id
),
contact AS (
    SELECT pfr_player_id,
           SUM(rushing_yards_before_contact) * 1.0 / SUM(carries) AS before_contact,
           SUM(rushing_yards_after_contact) * 1.0 / SUM(carries) AS after_contact
    FROM pfr_rushing
    GROUP BY pfr_player_id
)

SELECT substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
       p.team,
       (SELECT MAX(week) FROM player_games) AS last_week,
       w.carries * 1.0 / w.games AS carries,
       w.targets * 1.0 / w.games AS targets,
       c.before_contact, c.after_contact
FROM work w
JOIN players p ON p.player_id = w.player_id
JOIN contact c ON c.pfr_player_id = p.pfr_id
WHERE p.position = 'RB'
ORDER BY w.carries DESC
LIMIT 32;
