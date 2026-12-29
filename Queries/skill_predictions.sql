-- Goal: predict the fantasy points of every running back, receiver and tight end for the next week that has games left
-- Result: one row per player who had a carry or a target in one of his team's last two games, best prediction first
--
-- The idea: how many carries and targets he usually gets (newer games count more), what he usually does with them,
-- how much this week's defense gives up to his position, and how many points the betting line expects from his team.
--
-- Every prediction uses only games from BEFORE the target week.
-- "Blending" below means adding some average carries or targets to a player's real ones, so a small sample
-- can't produce an extreme rate. Bigger number = trust the sample less.
-- The blend sizes were picked by testing on the 2022-2024 seasons.

WITH
-- ===== DEFAULT SCORING, the same as in fantasy_points.sql =====
scoring AS (
    SELECT 1.0 AS per_catch, 0.1 AS per_yard, 6.0 AS per_td, 2.0 AS per_two_point, -2.0 AS per_fumble_lost
),

-- The week to predict: the first one with an unplayed game (or the last week if none are left)
target AS (
    SELECT season,
           COALESCE(MIN(CASE WHEN home_score IS NULL THEN week END), MAX(week)) AS week
    FROM games
    WHERE game_type = 'REG'
      AND season = (SELECT MAX(season) FROM games)
    GROUP BY season
),

-- Every earlier game of this season and the season before it
past AS (
    SELECT g.*, CASE WHEN g.position = 'FB' THEN 'RB' ELSE g.position END AS spot,
           g.season = t.season AS this_season, t.week - g.week AS weeks_ago
    FROM skill_games g
    JOIN target t ON (g.season = t.season AND g.week < t.week) OR g.season = t.season - 1
),
-- Newer games count more. A game from last season counts a little
weighted AS (
    SELECT p.*, CASE WHEN this_season THEN 3.0 / (weeks_ago + 2) ELSE 0.2 END AS weight FROM past p
),

-- This season's averages for each position, used for blending
league AS (
    SELECT spot,
           SUM(rushing_yards) * 1.0 / SUM(carries) AS yards_per_carry,
           SUM(rushing_tds) * 1.0 / SUM(carries) AS tds_per_carry,
           SUM(receptions) * 1.0 / SUM(targets) AS catch_rate,
           SUM(receiving_yards) * 1.0 / SUM(targets) AS yards_per_target,
           SUM(receiving_tds) * 1.0 / SUM(targets) AS tds_per_target,
           SUM(rushing_fumbles_lost + receiving_fumbles_lost) * 1.0 / SUM(carries + targets) AS fumbles_per_touch,
           SUM(rushing_2pt_conversions + receiving_2pt_conversions) * 1.0 / SUM(carries + targets) AS two_points_per_touch
    FROM past WHERE this_season GROUP BY spot
),

-- What each player usually does
usual AS (
    SELECT player_id, SUM(weight * carries) / SUM(weight) AS carries, SUM(weight * targets) / SUM(weight) AS targets,
           SUM(carries) AS all_carries, SUM(rushing_yards) AS rushing_yards, SUM(rushing_tds) AS rushing_tds,
           SUM(targets) AS all_targets, SUM(receptions) AS receptions, SUM(receiving_yards) AS receiving_yards,
           SUM(receiving_tds) AS receiving_tds
    FROM weighted GROUP BY player_id
),

-- The points each defense gives up to each position, next to what its opponents usually score
game_points AS (
    SELECT game_id, team, opponent_team, spot,
           SUM(receptions * 1.0 + (rushing_yards + receiving_yards) * 0.1 + (rushing_tds + receiving_tds) * 6.0) AS points
    FROM past WHERE this_season GROUP BY game_id, team, opponent_team, spot
),
team_average AS (
    SELECT team, spot, AVG(points) AS points FROM game_points GROUP BY team, spot
),
defense AS (
    SELECT g.opponent_team AS team, g.spot,
           (SUM(g.points) + 60 * AVG(a.points)) / (SUM(a.points) + 60 * AVG(a.points)) AS factor
    FROM game_points g JOIN team_average a ON a.team = g.team AND a.spot = g.spot
    GROUP BY g.opponent_team, g.spot
),

-- Each player's newest game this season, and his team's last two weeks with a game
newest AS (
    SELECT player_id, player_name, team, spot, MAX(week) AS week FROM past WHERE this_season GROUP BY player_id
),
team_weeks AS (
    SELECT team, week, ROW_NUMBER() OVER (PARTITION BY team ORDER BY week DESC) AS place
    FROM (SELECT DISTINCT team, week FROM past WHERE this_season)
),
active AS (
    SELECT n.* FROM newest n JOIN team_weeks w ON w.team = n.team AND w.week = n.week AND w.place <= 2
),

-- The matchups to predict. A positive spread_line means the home team is favored by that
-- much, so (total + spread) / 2 is what the betting line expects the HOME team to score
matchups AS (
    SELECT g.home_team AS team, g.away_team AS opponent, 'vs' AS place, g.week,
           (g.total_line + g.spread_line) / 2.0 AS line_points
    FROM games g JOIN target t ON t.season = g.season AND t.week = g.week
    WHERE g.game_type = 'REG'
    UNION ALL
    SELECT g.away_team, g.home_team, '@', g.week, (g.total_line - g.spread_line) / 2.0
    FROM games g JOIN target t ON t.season = g.season AND t.week = g.week
    WHERE g.game_type = 'REG'
),

-- Turn all of that into expected stats
expected AS (
    SELECT a.player_id, a.player_name AS player, a.spot AS position, m.team, m.week, m.place || ' ' || m.opponent AS matchup,
           u.carries AS carries,
           u.targets AS targets,
           (u.rushing_yards + 50 * l.yards_per_carry) / (u.all_carries + 50) AS yards_per_carry,
           (u.rushing_tds + 800 * l.tds_per_carry) / (u.all_carries + 800) AS tds_per_carry,
           (u.receptions + 300 * l.catch_rate) / (u.all_targets + 300) AS catch_rate,
           (u.receiving_yards + 120 * l.yards_per_target) / (u.all_targets + 120) AS yards_per_target,
           (u.receiving_tds + 800 * l.tds_per_target) / (u.all_targets + 800) AS tds_per_target,
           l.fumbles_per_touch, l.two_points_per_touch,
           COALESCE(d.factor, 1) AS defense,
           -- above 1 when the betting line expects more points than an average team (no line yet = 1)
           COALESCE(m.line_points / (SELECT AVG(line_points) FROM matchups), 1) AS line_factor
    FROM active a
    JOIN usual u ON u.player_id = a.player_id
    JOIN matchups m ON m.team = a.team
    JOIN league l ON l.spot = a.spot
    LEFT JOIN defense d ON d.team = m.opponent AND d.spot = a.spot
)

SELECT e.position, e.team, e.week, e.matchup, e.player, e.player_id,
       ROUND(e.defense * SQRT(e.line_factor) * (
             e.targets * (e.catch_rate * s.per_catch + e.yards_per_target * s.per_yard)
             + e.carries * e.yards_per_carry * s.per_yard
             + (e.carries * e.tds_per_carry + e.targets * e.tds_per_target) * SQRT(e.line_factor) * s.per_td)
             + (e.carries + e.targets) * (e.two_points_per_touch * s.per_two_point
                                          + e.fumbles_per_touch * s.per_fumble_lost), 2) AS predicted_points
FROM expected e CROSS JOIN scoring s
ORDER BY e.position, predicted_points DESC, e.player_id;
