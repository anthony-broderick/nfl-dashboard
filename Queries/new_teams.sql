-- Goal: which players changed teams after the season, and what are they bringing?
-- Result: one row per player who is on another team now, best first at each position. Empty until the season is over
--
-- DEF = defenders, with 1 point per tackle, 2 per sack and 4 per interception

WITH last AS (SELECT season FROM games WHERE game_type = 'SB' AND home_score IS NOT NULL AND season = (SELECT MAX(season) FROM games)),
moved AS (
    SELECT CASE WHEN s.position IN ('QB', 'RB', 'WR', 'TE', 'K') THEN s.position ELSE 'DEF' END AS position, s.player_name AS name,
           s.position AS real_position, s.team AS old_team, p.latest_team AS team, s.season,
           CASE WHEN s.position IN ('QB', 'RB', 'WR', 'TE', 'K') THEN s.points ELSE s.tackles + 2 * s.def_sacks + 4 * s.def_interceptions END AS value
    FROM seasons s JOIN last l ON l.season = s.season JOIN people p ON p.player_id = s.player_id
    WHERE p.latest_team <> s.team AND p.latest_team IS NOT NULL AND p.status NOT IN ('RET', 'CUT')
)

SELECT *, real_position || ', from ' || old_team AS note, ROW_NUMBER() OVER (PARTITION BY position ORDER BY value DESC, name) AS place
FROM moved WHERE value > 0 ORDER BY position, place;
