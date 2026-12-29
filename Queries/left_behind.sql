-- Goal: which teams lost the most work, and have the most to hand out?
-- Result: one row per team and kind of work, with the share that belonged to players who are gone. Empty until the season is over

WITH last AS (SELECT season FROM games WHERE game_type = 'SB' AND home_score IS NOT NULL AND season = (SELECT MAX(season) FROM games)),
work AS (
    SELECT 'RB' AS position, s.team, s.player_name, s.carries AS amount, p.latest_team <> s.team OR p.status IN ('RET', 'CUT') AS gone
    FROM seasons s JOIN last l ON l.season = s.season JOIN people p ON p.player_id = s.player_id WHERE s.position = 'RB'
    UNION ALL
    SELECT s.position, s.team, s.player_name, s.targets, p.latest_team <> s.team OR p.status IN ('RET', 'CUT')
    FROM seasons s JOIN last l ON l.season = s.season JOIN people p ON p.player_id = s.player_id WHERE s.position IN ('WR', 'TE')
),
shares AS (
    SELECT position, team, SUM(gone * amount) * 1.0 / SUM(amount) AS value, MAX(gone * amount) AS most,
           player_name      -- SQLite takes the name from the MAX row
    FROM work GROUP BY position, team
)

SELECT position, team, team AS name, 'most by ' || player_name AS note, value,
       ROW_NUMBER() OVER (PARTITION BY position ORDER BY value DESC, team) AS place, (SELECT season FROM last) AS season
FROM shares WHERE value > 0 ORDER BY position, place;
