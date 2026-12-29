-- Goal: how have this season's best done over three seasons?
-- Result: one row per season for the four best per position who played in all three
--
-- yards = fantasy points per game (total sacks for pass rushers, called PR)

WITH rates AS (
    SELECT player_id, season, player_name, team, position, games, points / games AS rate
    FROM seasons WHERE position IN ('QB', 'RB', 'WR', 'TE') AND games >= 4
    UNION ALL
    SELECT player_id, season, player_name, team, 'PR', games, def_sacks FROM seasons WHERE def_sacks > 0
),
last AS (SELECT MAX(season) AS season FROM seasons),
regulars AS (
    SELECT position, player_id FROM rates WHERE season > (SELECT season FROM last) - 3
    GROUP BY position, player_id HAVING COUNT(*) = 3
),
ranked AS (
    SELECT r.*, ROW_NUMBER() OVER (PARTITION BY r.position ORDER BY r.rate DESC, r.player_id) AS place
    FROM rates r JOIN regulars g ON g.player_id = r.player_id AND g.position = r.position
    WHERE r.season = (SELECT season FROM last)
      AND r.games * 2 >= (SELECT MAX(games) FROM seasons WHERE season = (SELECT season FROM last))
)

SELECT k.position, k.place, k.player_name AS player, k.team, r.season AS week, r.rate AS yards
FROM ranked k JOIN rates r ON r.player_id = k.player_id AND r.position = k.position AND r.season > (SELECT season FROM last) - 3
WHERE k.place <= 4 ORDER BY k.position, k.place, r.season;
