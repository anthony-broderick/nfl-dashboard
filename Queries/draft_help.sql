-- Goal: which fantasy positions should the worst teams draft?
-- Result: five rows (QB, RB, WR, TE, DEF) for each of the three teams with the worst records, worst team first,
--         with its fantasy points per game there, the league average and its place in the league
--
-- Equal records: the team with the easier schedule comes first, like in the draft order. Traded picks don't matter here.
-- Needs the fantasy table (see fantasy_points.sql) and the def_scores table, which make_insights.py makes from def_results.sql

WITH sides AS (
    SELECT home_team AS team, away_team AS opponent, home_score - away_score AS margin FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, home_team, away_score - home_score FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
),
all_games AS (      -- the schedule's strength counts every game, also the ones still to come
    SELECT home_team AS team, away_team AS opponent FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG'
    UNION ALL
    SELECT away_team, home_team FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG'
),
records AS (
    SELECT team, COUNT(*) AS games, AVG((margin > 0) + (margin = 0) * 0.5) AS share,
           SUM(margin > 0) || '-' || SUM(margin < 0) || CASE WHEN SUM(margin = 0) > 0 THEN '-' || SUM(margin = 0) ELSE '' END AS record
    FROM sides GROUP BY team
),
worst AS (
    SELECT r.team, r.record, ROW_NUMBER() OVER (ORDER BY r.share, AVG(o.share), r.team) AS spot
    FROM records r JOIN all_games g ON g.team = r.team JOIN records o ON o.team = g.opponent
    GROUP BY r.team
),
positions (position, number) AS (VALUES ('QB', 1), ('RB', 2), ('WR', 3), ('TE', 4), ('DEF', 5)),
scored AS (
    SELECT game_team AS team, position, SUM(points) AS points FROM fantasy WHERE position <> 'K' GROUP BY game_team, position
    UNION ALL
    SELECT team, 'DEF', SUM(actual) FROM def_scores GROUP BY team
),
per_game AS (
    SELECT r.team, p.position, p.number, COALESCE(s.points, 0) * 1.0 / r.games AS points
    FROM records r CROSS JOIN positions p LEFT JOIN scored s ON s.team = r.team AND s.position = p.position
),
compared AS (
    SELECT *, AVG(points) OVER (PARTITION BY position) AS average, RANK() OVER (PARTITION BY position ORDER BY points DESC) AS place FROM per_game
)

SELECT w.spot, w.team, d.nick, w.record, c.position, c.points, c.average, c.place, (SELECT MAX(week) FROM def_scores) AS last_week
FROM worst w JOIN compared c ON c.team = w.team JOIN divisions d ON d.team = w.team
WHERE w.spot <= 3 ORDER BY w.spot, c.number;
