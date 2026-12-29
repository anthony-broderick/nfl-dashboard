-- Goal: how many fantasy points per game will each player and defense score next season?
-- Result: one row per player with at least four games this season, best first at each position
--
-- make_insights.py saves this as a temporary table (season_predictions). Needs the all_results table.
-- The weights come from every season from 2011 to 2023. On 2024 to 2026 together the typical miss was smaller than when
-- just using last season's average, at every position. A second-year player gets a boost, and age costs points
-- after 28. Kickers and defenses change so much each year that most of the prediction is the league average

WITH last AS (SELECT MAX(season) AS season FROM seasons),
weights (position, base, this_year, year_before, per_year_after_28, first_year, second_year) AS (
    VALUES ('QB',  0.55, 0.64, 0.26,  0.0,  0.8,  0.4),
           ('RB',  0.41, 0.67, 0.16, -0.30, 0.8,  0.7),
           ('WR', -0.50, 0.68, 0.27, -0.30, 1.6,  0.9),
           ('TE',  0.44, 0.67, 0.17, -0.08, 1.8,  0.6),
           ('K',   5.83, 0.28, 0.0,   0.0,  0.0,  0.0)
),
players AS (
    SELECT s.position, s.player_id, s.player_name AS player, p.latest_team AS team, s.season + 1 AS season,
           s.points / s.games AS before,
           COALESCE((SELECT b.points / b.games FROM seasons b
                     WHERE b.player_id = s.player_id AND b.season = s.season - 1 AND b.games >= 4), s.points / s.games) AS year_before,
           s.season + 1 - CAST(substr(p.birth_date, 1, 4) AS INTEGER) AS age,
           s.season - p.rookie_season + 1 AS years
    FROM seasons s JOIN people p ON p.player_id = s.player_id
    WHERE s.season = (SELECT season FROM last) AND s.games >= 4 AND p.status NOT IN ('RET', 'CUT')
      AND (s.position <> 'K' OR s.fg_att >= 8)
),
predicted AS (
    SELECT p.position, p.player_id, p.player, p.team, p.season, p.years, p.before,
           w.base + w.this_year * p.before + w.year_before * p.year_before + w.per_year_after_28 * MAX(0, COALESCE(p.age, 27) - 28)
             + CASE p.years WHEN 1 THEN w.first_year WHEN 2 THEN w.second_year ELSE 0 END AS value
    FROM players p JOIN weights w ON w.position = p.position
    UNION ALL
    SELECT 'DEF', team, team, team, (SELECT season FROM last) + 1, NULL, AVG(actual), 4.68 + 0.29 * AVG(actual)
    FROM all_results WHERE position = 'def' GROUP BY team
)

SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY value DESC, player) AS place,
       ROW_NUMBER() OVER (PARTITION BY position ORDER BY before DESC, player) AS place_before
FROM predicted ORDER BY position, place;
