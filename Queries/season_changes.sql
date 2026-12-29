-- Goal: who changed the most since last season?
-- Result: one row per player with at least four games in both seasons: fantasy points per game then and now
--
-- moved = he has a new team, second_year = last season was his first. Defenders (DEF) use tackles, sacks and picks:
-- 1 per tackle, 2 per sack, 4 per interception

WITH rates AS (
    SELECT player_id, season, player_name, team, position, games, points / games AS rate, NULL AS made, NULL AS tries
    FROM seasons WHERE position IN ('QB', 'RB', 'WR', 'TE') AND games >= 4
    UNION ALL
    SELECT player_id, season, player_name, team, 'K', games, fg_made * 1.0 / fg_att, fg_made, fg_att FROM seasons WHERE fg_att >= 10
    UNION ALL
    SELECT s.player_id, s.season, s.player_name, s.team, 'DEF', s.games,
           (s.tackles + 2 * s.def_sacks + 4 * s.def_interceptions) * 1.0 / s.games, NULL, NULL
    FROM seasons s WHERE s.games >= 4 AND s.tackles > 0 AND s.position NOT IN ('QB', 'RB', 'WR', 'TE', 'K')
),
last AS (SELECT MAX(season) AS season FROM seasons),
pairs AS (
    SELECT n.position, n.player_id, n.player_name AS player, n.team, o.rate AS before, n.rate AS now, n.rate - o.rate AS value,
           n.team <> o.team AS moved, p.rookie_season = o.season AS second_year
    FROM rates n
    JOIN rates o ON o.player_id = n.player_id AND o.position = n.position AND o.season = n.season - 1
    LEFT JOIN people p ON p.player_id = n.player_id
    WHERE n.season = (SELECT season FROM last)
)

SELECT p.*, (SELECT season FROM last) AS season, (SELECT MAX(week) FROM player_games) AS last_week,
       ROW_NUMBER() OVER (PARTITION BY position, moved ORDER BY MAX(before, now) DESC, player_id) AS moved_place,
       ROW_NUMBER() OVER (PARTITION BY position, second_year ORDER BY MAX(before, now) DESC, player_id) AS second_place
FROM pairs p;
