-- Goal: who gets the ball on each team?
-- Result: one row per team, kind (RB carries, WR targets, TE targets) and player, the top three for each

WITH touches AS (
    SELECT g.team, g.week, g.player_id, p.last_name AS player,
           CASE p.position WHEN 'RB' THEN 'rb' WHEN 'WR' THEN 'wr' WHEN 'TE' THEN 'te' END AS kind,
           CASE WHEN p.position = 'RB' THEN g.carries ELSE g.targets END AS touches
    FROM player_games g
    JOIN players p ON p.player_id = g.player_id
    WHERE p.position IN ('RB', 'WR', 'TE')
),
teams AS (
    -- everyone's carries and targets, quarterbacks too
    SELECT team, SUM(carries) AS carries, SUM(targets) AS targets FROM player_games GROUP BY team
),
ranked AS (
    SELECT team, kind, player, SUM(touches) AS touches,
           ROW_NUMBER() OVER (PARTITION BY team, kind ORDER BY SUM(touches) DESC) AS place
    FROM touches
    GROUP BY team, kind, player_id
)

SELECT p.kind, p.team, p.player, p.place,
       p.touches * 1.0 / CASE p.kind WHEN 'rb' THEN t.carries ELSE t.targets END AS share,
       (SELECT MAX(week) FROM touches) AS last_week
FROM ranked p
JOIN teams t ON t.team = p.team
WHERE p.place <= 3 AND p.touches > 0
ORDER BY p.kind, p.team, p.place;
