-- Goal: who gets the ball near the end zone?
-- Result: one row per quarterback (passes and runs inside the 20), and the ten biggest shares of a team's
-- red zone carries (backs) and targets (receivers and tight ends)

WITH near AS (
    SELECT * FROM plays WHERE season_type = 'REG' AND down IS NOT NULL AND yardline_100 <= 20 AND play_type IN ('run', 'pass')
),
carries AS (
    SELECT posteam, rusher_player_id AS player_id, COUNT(*) AS plays,
           SUM(COUNT(*)) OVER (PARTITION BY posteam) AS team_plays, SUM(rush_touchdown) AS tds
    FROM near WHERE rusher_player_id IS NOT NULL GROUP BY posteam, rusher_player_id
),
targets AS (
    SELECT posteam, receiver_player_id AS player_id, COUNT(*) AS plays,
           SUM(COUNT(*)) OVER (PARTITION BY posteam) AS team_plays, SUM(pass_touchdown) AS tds
    FROM near WHERE receiver_player_id IS NOT NULL GROUP BY posteam, receiver_player_id
),
passes AS (
    SELECT passer_id AS player_id, COUNT(*) AS passes FROM near
    WHERE play_type = 'pass' AND passer_id IS NOT NULL AND sack = 0 GROUP BY passer_id
),
shares AS (
    SELECT p.position, p.player_id, p.team, substr(p.full_name, 1, 1) || '.' || p.last_name AS name, c.plays || ' carries, ' || c.tds || CASE WHEN c.tds = 1 THEN ' TD' ELSE ' TDs' END AS note,
           c.plays * 1.0 / c.team_plays AS value
    FROM carries c JOIN players p ON p.player_id = c.player_id WHERE p.position = 'RB'
    UNION ALL
    SELECT p.position, p.player_id, p.team, substr(p.full_name, 1, 1) || '.' || p.last_name, t.plays || ' targets, ' || t.tds || CASE WHEN t.tds = 1 THEN ' TD' ELSE ' TDs' END,
           t.plays * 1.0 / t.team_plays
    FROM targets t JOIN players p ON p.player_id = t.player_id WHERE p.position IN ('WR', 'TE')
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY value DESC, player_id) AS place FROM shares
),
last AS (SELECT MAX(week) AS week FROM near)

SELECT position, team, name, note, value, NULL AS player, NULL AS passes, NULL AS runs, (SELECT week FROM last) AS last_week, place
FROM ranked WHERE place <= 10
UNION ALL
SELECT 'QB', p.team, NULL, NULL, NULL, substr(p.full_name, 1, 1) || '.' || p.last_name, a.passes, COALESCE(c.plays, 0), (SELECT week FROM last), 0
FROM passes a JOIN players p ON p.player_id = a.player_id
LEFT JOIN (SELECT player_id, SUM(plays) AS plays FROM carries GROUP BY player_id) c ON c.player_id = a.player_id
WHERE p.position = 'QB' AND a.passes >= 2 * (SELECT week FROM last)
ORDER BY position, place;
