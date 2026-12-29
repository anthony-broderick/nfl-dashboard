-- Goal: does a fast 40 or a long jump help in the NFL?
-- Result: the 24 best per group from the last five draft classes, with their combine number
--
-- Backs, receivers and tight ends: 40 time and rookie yards. Defensive backs: 40 time and interceptions so far.
-- Pass rushers: broad jump and sacks so far

WITH classes AS (
    SELECT c.*, p.player_id, p.rookie_season FROM combine c JOIN people p ON p.pfr_id = c.pfr_id
    WHERE p.rookie_season > (SELECT MAX(season) FROM seasons) - 5
),
scores AS (
    SELECT CASE WHEN c.position IN ('CB', 'S', 'SAF', 'DB') THEN 'DB' WHEN c.position IN ('DE', 'EDGE', 'OLB') THEN 'PR'
                ELSE c.position END AS position_group,
           s.player_name AS player, s.team, MAX(s.season) AS last_season,      -- the MAX picks his newest team
           CASE WHEN c.position IN ('DE', 'EDGE', 'OLB') THEN c.broad_jump ELSE c.forty END AS test,
           SUM(CASE WHEN c.position IN ('CB', 'S', 'SAF', 'DB') THEN s.def_interceptions
                    WHEN c.position IN ('DE', 'EDGE', 'OLB') THEN s.def_sacks
                    WHEN s.season = c.rookie_season THEN s.rushing_yards + s.receiving_yards END) AS value
    FROM classes c JOIN seasons s ON s.player_id = c.player_id
    WHERE c.position IN ('RB', 'WR', 'TE', 'CB', 'S', 'SAF', 'DB', 'DE', 'EDGE', 'OLB')
    GROUP BY c.player_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position_group ORDER BY value DESC, player) AS place
    FROM scores WHERE test IS NOT NULL AND value > 0
)

SELECT *, (SELECT MAX(week) FROM player_games) AS last_week,
       (SELECT MAX(season) FROM seasons) - 4 AS first_season
FROM ranked WHERE place <= 24;
