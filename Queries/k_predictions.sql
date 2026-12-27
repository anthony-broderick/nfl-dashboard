-- Goal: predict each team's kicker's fantasy points for the next week that has games left
-- Result: one row per team playing that week, best prediction first
--
-- The idea: red zone trips either end in a touchdown (an extra point) or stall (a short
-- field goal, unless the team goes for it). Longer kicks come from how often the team
-- tries them. Then the kicker's own accuracy from each range decides how many go in.
--
-- Every prediction uses only games from BEFORE the target week.
-- "Blending" below means adding some league-average results to a team's real results,
-- so a small sample can't produce an extreme rate. Bigger number = trust the team less.
-- The blend sizes were picked by testing on the 2022-2024 seasons.

WITH
-- ===== DEFAULT SCORING =====
-- The website lets people change these, so the chart does its own math with the
-- expected stats below. If you change a default here, change it in Tableau and k.html too
scoring AS (
    SELECT 3.0 AS per_fg_0_39, 4.0 AS per_fg_40_49, 5.0 AS per_fg_50_up,
           1.0 AS per_xp, -1.0 AS per_fg_missed, 0.0 AS per_xp_missed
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

-- This season's plays from before the target week
past_plays AS (
    SELECT p.*
    FROM plays p
    JOIN target t ON t.season = p.season AND p.week < t.week
    WHERE p.season_type = 'REG'
),

-- One row per drive: did it have a play inside the 20, and did the offense score a touchdown?
drives AS (
    SELECT game_id, posteam, defteam, fixed_drive,
           MAX(down IS NOT NULL AND yardline_100 <= 20) AS red_zone,
           MAX(touchdown = 1 AND td_team = posteam AND play_type IN ('run', 'pass')) AS td
    FROM past_plays
    WHERE posteam IS NOT NULL
    GROUP BY game_id, posteam, defteam, fixed_drive
),

-- One row per team per game, with everything the prediction counts
drive_games AS (
    SELECT game_id, posteam, defteam,
           SUM(red_zone) AS trips,
           SUM(red_zone * td) AS trip_tds,
           SUM(td) AS tds
    FROM drives
    GROUP BY game_id, posteam, defteam
),
play_games AS (
    SELECT game_id, posteam,
           -- field goals tried from each range. "far_short" ones are under 40 yards
           -- but were kicked from outside the red zone
           SUM(field_goal_result IS NOT NULL AND yardline_100 <= 20) AS red_zone_fgs,
           SUM(field_goal_result IS NOT NULL AND yardline_100 > 20 AND kick_distance < 40) AS far_short_fgs,
           SUM(field_goal_result IS NOT NULL AND kick_distance < 40) AS fgs_0_39,
           SUM(field_goal_result IS NOT NULL AND kick_distance BETWEEN 40 AND 49) AS fgs_40_49,
           SUM(field_goal_result IS NOT NULL AND kick_distance >= 50) AS fgs_50_up,
           SUM(extra_point_result IS NOT NULL) AS xps,
           -- 4th downs within kicking range (the opponent's 40 or closer)
           SUM(down = 4 AND yardline_100 <= 40
               AND play_type IN ('run', 'pass', 'field_goal', 'punt')) AS fourth_downs,
           SUM(down = 4 AND yardline_100 <= 40
               AND play_type IN ('run', 'pass')) AS went_for_it
    FROM past_plays
    WHERE posteam IS NOT NULL
    GROUP BY game_id, posteam
),
team_games AS (
    SELECT d.*, p.red_zone_fgs, p.far_short_fgs, p.fgs_0_39, p.fgs_40_49, p.fgs_50_up,
           p.xps, p.fourth_downs, p.went_for_it
    FROM drive_games d
    JOIN play_games p ON p.game_id = d.game_id AND p.posteam = d.posteam
),

-- Per-game averages for each offense, for what each defense allows, and for the league.
-- (AVG(x) / AVG(y) is a rate, because both count the same games)
off_avg AS (
    SELECT posteam AS team, COUNT(*) AS games,
           AVG(trips) AS trips, AVG(trip_tds) AS trip_tds, AVG(tds) AS tds,
           AVG(fgs_0_39) AS fgs_0_39, AVG(fgs_40_49) AS fgs_40_49, AVG(fgs_50_up) AS fgs_50_up,
           AVG(fourth_downs) AS fourth_downs, AVG(went_for_it) AS went_for_it
    FROM team_games GROUP BY posteam
),
def_avg AS (
    SELECT defteam AS team, COUNT(*) AS games,
           AVG(trips) AS trips, AVG(trip_tds) AS trip_tds,
           AVG(fgs_40_49) AS fgs_40_49, AVG(fgs_50_up) AS fgs_50_up
    FROM team_games GROUP BY defteam
),
league AS (
    SELECT AVG(trips) AS trips,
           AVG(trip_tds) / AVG(trips) AS trip_td_rate,
           AVG(tds) - AVG(trip_tds) AS other_tds,
           AVG(red_zone_fgs) / (AVG(trips) - AVG(trip_tds)) AS stall_fg_rate,
           AVG(far_short_fgs) AS far_short_fgs,
           AVG(fgs_40_49) AS fgs_40_49, AVG(fgs_50_up) AS fgs_50_up,
           AVG(xps) / AVG(tds) AS xps_per_td,
           AVG(went_for_it) / AVG(fourth_downs) AS go_rate
    FROM team_games
),

-- The same numbers after blending
off_rates AS (
    SELECT o.team,
           (o.games * o.trips + 20 * l.trips) / (o.games + 20) AS trips,
           (o.games * o.trip_tds + 40 * l.trip_td_rate) / (o.games * o.trips + 40) AS trip_td_rate,
           (o.games * (o.tds - o.trip_tds) + 30 * l.other_tds) / (o.games + 30) AS other_tds,
           (o.games * o.fgs_40_49 + 40 * l.fgs_40_49) / (o.games + 40) AS fgs_40_49,
           (o.games * o.fgs_50_up + 40 * l.fgs_50_up) / (o.games + 40) AS fgs_50_up,
           (o.games * o.went_for_it + 60 * l.go_rate) / (o.games * o.fourth_downs + 60) AS go_rate
    FROM off_avg o CROSS JOIN league l
),
def_rates AS (
    SELECT d.team,
           (d.games * d.trips + 20 * l.trips) / (d.games + 20) AS trips,
           (d.games * d.trip_tds + 40 * l.trip_td_rate) / (d.games * d.trips + 40) AS trip_td_rate,
           (d.games * d.fgs_40_49 + 40 * l.fgs_40_49) / (d.games + 40) AS fgs_40_49,
           (d.games * d.fgs_50_up + 40 * l.fgs_50_up) / (d.games + 40) AS fgs_50_up
    FROM def_avg d CROSS JOIN league l
),

-- Each team's current kicker: whoever kicked for it most recently
kickers AS (
    SELECT posteam AS team, kicker_player_id, kicker_player_name
    FROM (
        SELECT k.posteam, k.kicker_player_id, k.kicker_player_name,
               ROW_NUMBER() OVER (PARTITION BY k.posteam ORDER BY k.week DESC, k.play_id DESC) AS newest
        FROM kicks k
        JOIN target t ON t.season = k.season AND k.week < t.week
    )
    WHERE newest = 1
),

-- Every kick from this season and the three before it (one season is too few to judge a kicker)
past_kicks AS (
    SELECT k.kicker_player_id,
           CASE WHEN k.extra_point_result IS NOT NULL THEN 'xp'
                WHEN k.kick_distance < 40 THEN '0_39'
                WHEN k.kick_distance < 50 THEN '40_49'
                ELSE '50_up' END AS kind,
           COALESCE(k.field_goal_result = 'made', k.extra_point_result = 'good') AS made
    FROM kicks k
    JOIN target t ON k.season < t.season OR k.week < t.week
),
league_accuracy AS (
    SELECT kind, AVG(made) AS make_rate FROM past_kicks GROUP BY kind
),

-- Each kicker's chance to make each kind of kick, blended with 40 average kicks
accuracy AS (
    SELECT k.team, a.kind,
           (COALESCE(SUM(p.made), 0) + 40 * a.make_rate) / (COUNT(p.made) + 40) AS make_rate
    FROM kickers k
    CROSS JOIN league_accuracy a
    LEFT JOIN past_kicks p ON p.kicker_player_id = k.kicker_player_id AND p.kind = a.kind
    GROUP BY k.team, a.kind, a.make_rate
),
kicker_rates AS (
    SELECT team,
           MAX(CASE WHEN kind = '0_39' THEN make_rate END) AS make_0_39,
           MAX(CASE WHEN kind = '40_49' THEN make_rate END) AS make_40_49,
           MAX(CASE WHEN kind = '50_up' THEN make_rate END) AS make_50_up,
           MAX(CASE WHEN kind = 'xp' THEN make_rate END) AS make_xp
    FROM accuracy GROUP BY team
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

-- Put each offense next to the defense it faces. "Offense + defense - league average" means
-- two average teams give an average result, and each side can push it up or down.
-- Red zone trips also go up or down with the betting line (no line yet = no change)
combined AS (
    SELECT m.*,
           (o.trips + d.trips - l.trips)
             * COALESCE(m.line_points / (SELECT AVG(line_points) FROM matchups), 1) AS trips,
           o.trip_td_rate + d.trip_td_rate - l.trip_td_rate AS trip_td_rate,
           o.other_tds,
           o.fgs_40_49 + d.fgs_40_49 - l.fgs_40_49 AS tries_40_49,
           o.fgs_50_up + d.fgs_50_up - l.fgs_50_up AS tries_50_up,
           -- above 1 for teams that kick on 4th down more than most, below 1 for teams that go for it
           (1 - o.go_rate) / (1 - l.go_rate) AS kick_on_fourth,
           l.stall_fg_rate, l.far_short_fgs, l.xps_per_td
    FROM matchups m
    JOIN off_rates o ON o.team = m.team
    JOIN def_rates d ON d.team = m.opponent
    CROSS JOIN league l
),
tries AS (
    SELECT c.*,
           c.trips * (1 - c.trip_td_rate) * c.stall_fg_rate * c.kick_on_fourth + c.far_short_fgs AS tries_0_39,
           (c.trips * c.trip_td_rate + c.other_tds) * c.xps_per_td AS tries_xp
    FROM combined c
),

-- Tries times the chance to make each one
expected AS (
    SELECT t.*, k.make_0_39, k.make_40_49, k.make_50_up,
           t.tries_0_39 * k.make_0_39 AS fg_0_39,
           t.tries_40_49 * k.make_40_49 AS fg_40_49,
           t.tries_50_up * k.make_50_up AS fg_50_up,
           t.tries_0_39 * (1 - k.make_0_39) + t.tries_40_49 * (1 - k.make_40_49)
             + t.tries_50_up * (1 - k.make_50_up) AS fg_missed,
           t.tries_xp * k.make_xp AS xp_made,
           t.tries_xp * (1 - k.make_xp) AS xp_missed
    FROM tries t
    JOIN kicker_rates k ON k.team = t.team
)

-- Turn the expected stats into fantasy points.
-- The columns after xp_missed are this season's real numbers, to show why a kicker ranks where he does
SELECT e.team,
       e.week,
       e.place || ' ' || e.opponent AS matchup,
       k.kicker_player_name AS kicker,
       ROUND(e.fg_0_39 * s.per_fg_0_39
             + e.fg_40_49 * s.per_fg_40_49
             + e.fg_50_up * s.per_fg_50_up
             + e.fg_missed * s.per_fg_missed
             + e.xp_made * s.per_xp
             + e.xp_missed * s.per_xp_missed, 2) AS predicted_points,
       ROUND(e.fg_0_39, 4) AS fg_0_39,
       ROUND(e.fg_40_49, 4) AS fg_40_49,
       ROUND(e.fg_50_up, 4) AS fg_50_up,
       ROUND(e.fg_missed, 4) AS fg_missed,
       ROUND(e.xp_made, 4) AS xp_made,
       ROUND(e.xp_missed, 4) AS xp_missed,
       ROUND(o.trips, 2) AS red_zone_trips,
       ROUND(o.trip_tds / o.trips, 4) AS red_zone_td_rate,
       ROUND(d.trips, 2) AS opp_red_zone_trips_allowed,
       ROUND(d.trip_tds / d.trips, 4) AS opp_red_zone_td_rate_allowed,
       ROUND(o.went_for_it / o.fourth_downs, 4) AS fourth_down_go_rate,
       ROUND(o.fgs_0_39, 2) AS tries_per_game_0_39,
       ROUND(o.fgs_40_49, 2) AS tries_per_game_40_49,
       ROUND(o.fgs_50_up, 2) AS tries_per_game_50_up,
       ROUND(e.make_0_39, 4) AS make_chance_0_39,
       ROUND(e.make_40_49, 4) AS make_chance_40_49,
       ROUND(e.make_50_up, 4) AS make_chance_50_up
FROM expected e
JOIN kickers k ON k.team = e.team
JOIN off_avg o ON o.team = e.team
JOIN def_avg d ON d.team = e.opponent
CROSS JOIN scoring s
ORDER BY predicted_points DESC, e.team;
