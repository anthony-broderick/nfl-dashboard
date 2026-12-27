-- Goal: predict each starting quarterback's fantasy points for the next week that has games left
-- Result: one row per team playing that week, best prediction first
--
-- The idea: how often his team should drop back to pass, how many yards he gains each time
-- (with and without a blitz), how many red zone trips should end in his passing touchdowns,
-- and how much he runs. His matchup and the betting line push each part up or down.
--
-- Every prediction uses only games from BEFORE the target week.
-- "Blending" below means adding some league-average plays to a player's real plays,
-- so a small sample can't produce an extreme rate. Bigger number = trust the sample less.
-- The blend sizes were picked by testing on the 2022-2024 seasons.

WITH
-- ===== DEFAULT SCORING =====
-- The website lets people change these, so the chart does its own math with the
-- expected stats below. If you change a default here, change it in Tableau and qb.html too
scoring AS (
    SELECT 0.04 AS per_pass_yard,      -- 1 point every 25 yards
           4.0 AS per_pass_td, -1.0 AS per_int,
           0.1 AS per_rush_yard,       -- 1 point every 10 yards
           6.0 AS per_rush_td, 2.0 AS per_two_point, -2.0 AS per_fumble_lost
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

-- How much each season counts towards what a quarterback usually does
season_weights AS (
    SELECT season, 1.0 AS weight FROM target
    UNION ALL SELECT season - 1, 0.5 FROM target
    UNION ALL SELECT season - 2, 0.25 FROM target
    UNION ALL SELECT season - 3, 0.1 FROM target
),

-- This season's plays from before the target week
past_plays AS (
    SELECT p.*,
           COALESCE(p.qb_dropback, 0) = 1 AS dropback,
           p.play_type IN ('run', 'pass') AND p.yardline_100 <= 20 AS red_zone,
           p.rusher_player_id IN (SELECT player_id FROM qb_games) AS qb_run
    FROM plays p
    JOIN target t ON t.season = p.season AND p.week < t.week
    WHERE p.season_type = 'REG' AND p.posteam IS NOT NULL AND p.down IS NOT NULL
),

-- One row per team per game
team_games AS (
    SELECT week, game_id, posteam, defteam,
           SUM(dropback) AS dropbacks,
           COUNT(DISTINCT CASE WHEN yardline_100 <= 20 THEN fixed_drive END) AS trips,
           SUM(red_zone) AS rz_plays,
           SUM(red_zone AND dropback) AS rz_passes,
           SUM(red_zone AND NOT dropback) AS rz_runs,
           SUM(red_zone AND NOT dropback AND COALESCE(qb_run, 0)) AS rz_qb_runs,
           SUM(red_zone AND COALESCE(pass_touchdown, 0)) AS rz_pass_tds,
           SUM(NOT COALESCE(red_zone, 0) AND COALESCE(pass_touchdown, 0)) AS far_pass_tds
    FROM past_plays
    GROUP BY week, game_id, posteam, defteam
),

-- Per-game averages for each offense
off_avg AS (
    SELECT posteam AS team, COUNT(*) AS games, AVG(dropbacks) AS dropbacks, AVG(trips) AS trips,
           SUM(rz_plays) AS rz_plays, SUM(rz_passes) AS rz_passes,
           SUM(rz_runs) AS rz_runs, SUM(rz_qb_runs) AS rz_qb_runs
    FROM team_games GROUP BY posteam
),
-- ...and for what each defense faces. extra_dropbacks compares each opponent with its own
-- average, so a defense isn't blamed for having played pass-happy teams
def_avg AS (
    SELECT g.defteam AS team, COUNT(*) AS games, AVG(g.trips) AS trips,
           AVG(g.dropbacks - o.dropbacks) AS extra_dropbacks
    FROM team_games g
    JOIN off_avg o ON o.team = g.posteam
    GROUP BY g.defteam
),

-- Every quarterback dropback from this season and the three before it
past_dropbacks AS (
    SELECT q.*, w.weight, t.season = q.season AS this_season,
           s.opponent_team AS defteam,
           CASE WHEN q.n_blitzers IS NOT NULL THEN q.n_blitzers > 0 END AS blitzed
    FROM qb_plays q
    JOIN target t ON q.season < t.season OR q.week < t.week
    JOIN season_weights w ON w.season = q.season
    LEFT JOIN qb_games s ON s.game_id = q.game_id AND s.player_id = q.passer_id
),
past_qb_games AS (
    SELECT q.*, w.weight, t.season = q.season AS this_season
    FROM qb_games q
    JOIN target t ON q.season < t.season OR q.week < t.week
    JOIN season_weights w ON w.season = q.season
),

-- League averages this season, used for blending
league_team AS (
    SELECT AVG(dropbacks) AS dropbacks, AVG(trips) AS trips,
           SUM(rz_pass_tds) * 1.0 / SUM(trips) AS pass_tds_per_trip,
           SUM(rz_passes) * 1.0 / SUM(rz_plays) AS rz_pass_rate,
           AVG(far_pass_tds) AS far_pass_tds,
           AVG(rz_runs) AS rz_runs,
           SUM(rz_qb_runs) * 1.0 / SUM(rz_runs) AS rz_qb_run_share
    FROM team_games
),
league_pass AS (
    SELECT AVG(COALESCE(passing_yards, 0)) AS yards,
           AVG(CASE WHEN blitzed = 1 THEN COALESCE(passing_yards, 0) END) AS blitz_yards,
           AVG(CASE WHEN blitzed = 0 THEN COALESCE(passing_yards, 0) END) AS other_yards,
           AVG(blitzed) AS blitz_rate,
           AVG(interception) AS int_rate,
           AVG(pass_touchdown) AS td_rate
    FROM past_dropbacks WHERE this_season
),
league_run AS (
    SELECT SUM(rushing_yards) * 1.0 / COUNT(DISTINCT game_id || team) AS yards,
           SUM(rushing_tds) * 1.0 / COUNT(DISTINCT game_id || team) AS tds,
           SUM(passing_2pt_conversions + rushing_2pt_conversions) * 1.0 / COUNT(*) AS two_points,
           SUM(rushing_fumbles_lost + sack_fumbles_lost) * 1.0 / COUNT(*) AS fumbles_lost
    FROM past_qb_games WHERE this_season
),

-- What each quarterback usually does (recent seasons count more)
qb_pass AS (
    SELECT passer_id,
           SUM(weight) AS dropbacks,
           SUM(weight * COALESCE(passing_yards, 0)) AS yards,
           SUM(weight * interception) AS ints,
           SUM(weight * pass_touchdown) AS tds,
           SUM(CASE WHEN blitzed = 1 THEN weight ELSE 0 END) AS blitz_dropbacks,
           SUM(CASE WHEN blitzed = 1 THEN weight * COALESCE(passing_yards, 0) ELSE 0 END) AS blitz_yards,
           SUM(CASE WHEN blitzed = 0 THEN weight ELSE 0 END) AS other_dropbacks,
           SUM(CASE WHEN blitzed = 0 THEN weight * COALESCE(passing_yards, 0) ELSE 0 END) AS other_yards
    FROM past_dropbacks GROUP BY passer_id
),
qb_run AS (
    SELECT player_id, SUM(weight) AS games,
           SUM(weight * rushing_yards) AS yards, SUM(weight * rushing_tds) AS tds
    FROM past_qb_games GROUP BY player_id
),

-- What each defense has allowed to quarterbacks this season
def_pass AS (
    SELECT defteam AS team, COUNT(*) AS dropbacks, COUNT(DISTINCT game_id) AS games,
           SUM(COALESCE(passing_yards, 0)) AS yards, SUM(interception) AS ints,
           COUNT(blitzed) AS charted, SUM(blitzed) AS blitzes,
           SUM(CASE WHEN blitzed = 1 THEN COALESCE(passing_yards, 0) ELSE 0 END) AS blitz_yards,
           SUM(CASE WHEN blitzed = 0 THEN COALESCE(passing_yards, 0) ELSE 0 END) AS other_yards
    FROM past_dropbacks WHERE this_season GROUP BY defteam
),
def_run AS (
    SELECT opponent_team AS team, COUNT(DISTINCT game_id) AS games, SUM(rushing_yards) AS yards
    FROM past_qb_games WHERE this_season GROUP BY opponent_team
),

-- Whoever threw the most in each team's latest game, in case no starter is listed yet
last_starters AS (
    SELECT team, player_id, player_name
    FROM (SELECT team, player_id, player_name,
                 ROW_NUMBER() OVER (PARTITION BY team ORDER BY week DESC, attempts DESC) AS newest
          FROM past_qb_games WHERE this_season)
    WHERE newest = 1
),

-- The matchups to predict. A positive spread_line means the home team is favored by that
-- much, so (total + spread) / 2 is what the betting line expects the HOME team to score
matchups AS (
    SELECT g.home_team AS team, g.away_team AS opponent, 'vs' AS place, g.week,
           g.home_qb_id AS qb_id, g.home_qb_name AS qb_name,
           (g.total_line + g.spread_line) / 2.0 AS line_points
    FROM games g JOIN target t ON t.season = g.season AND t.week = g.week
    WHERE g.game_type = 'REG'
    UNION ALL
    SELECT g.away_team, g.home_team, '@', g.week, g.away_qb_id, g.away_qb_name,
           (g.total_line - g.spread_line) / 2.0
    FROM games g JOIN target t ON t.season = g.season AND t.week = g.week
    WHERE g.game_type = 'REG'
),
starters AS (
    SELECT m.team, m.opponent, m.place, m.week,
           COALESCE(m.qb_id, s.player_id) AS qb_id,
           COALESCE((SELECT q.player_name FROM qb_games q WHERE q.player_id = m.qb_id LIMIT 1),
                    SUBSTR(m.qb_name, 1, 1) || '.' || SUBSTR(m.qb_name, INSTR(m.qb_name, ' ') + 1),
                    s.player_name) AS qb,
           m.line_points,
           -- above 1 when the betting line expects more points than an average team (no line yet = 1)
           COALESCE(m.line_points / (SELECT AVG(line_points) FROM matchups), 1) AS line_factor
    FROM matchups m
    LEFT JOIN last_starters s ON s.team = m.team
),

-- Put each quarterback next to the defense he faces. "Quarterback + defense - league average"
-- means two average sides give an average result, and each side can push it up or down
rates AS (
    SELECT m.*,
           (o.games * o.dropbacks + 12 * lt.dropbacks) / (o.games + 12)
             + d.games * d.extra_dropbacks / (d.games + 12) AS dropbacks,
           (o.games * o.trips + 20 * lt.trips) / (o.games + 20)
             + (d.games * d.trips + 20 * lt.trips) / (d.games + 20) - lt.trips AS trips,
           (o.rz_passes + 60 * lt.rz_pass_rate) / (o.rz_plays + 60) AS rz_pass_rate,
           (o.rz_runs + 8 * lt.rz_runs) / (o.games + 8) AS rz_runs,
           (o.rz_qb_runs + 20 * lt.rz_qb_run_share) / (o.rz_runs + 20) AS rz_qb_run_share,
           (dp.blitzes + 50 * lp.blitz_rate) / (dp.charted + 50) AS opp_blitz_rate,
           (COALESCE(qp.blitz_yards, 0) + 150 * lp.blitz_yards) / (COALESCE(qp.blitz_dropbacks, 0) + 150) AS qb_blitz_yards,
           (COALESCE(qp.other_yards, 0) + 150 * lp.other_yards) / (COALESCE(qp.other_dropbacks, 0) + 150) AS qb_other_yards,
           (dp.blitz_yards + 400 * lp.blitz_yards) / (dp.blitzes + 400) AS opp_blitz_yards,
           (dp.other_yards + 400 * lp.other_yards) / (dp.charted - dp.blitzes + 400) AS opp_other_yards,
           (COALESCE(qp.ints, 0) + 800 * lp.int_rate) / (COALESCE(qp.dropbacks, 0) + 800) AS qb_int_rate,
           (dp.ints + 800 * lp.int_rate) / (dp.dropbacks + 800) AS opp_int_rate,
           (COALESCE(qp.tds, 0) + 400 * lp.td_rate) / (COALESCE(qp.dropbacks, 0) + 400) AS qb_td_rate,
           (COALESCE(qr.yards, 0) + 3 * lr.yards) / (COALESCE(qr.games, 0) + 3) AS qb_run_yards,
           (dr.yards + 20 * lr.yards) / (dr.games + 20) AS opp_run_yards,
           (COALESCE(qr.tds, 0) + 8 * lr.tds) / (COALESCE(qr.games, 0) + 8) AS qb_run_tds,
           -- this season's real numbers, to show why a quarterback ranks where he does
           o.trips AS real_trips, o.rz_passes * 1.0 / o.rz_plays AS real_rz_pass_rate,
           o.rz_qb_runs * 1.0 / o.rz_runs AS real_rz_qb_run_share,
           d.extra_dropbacks AS real_extra_dropbacks,
           dp.yards * 1.0 / dp.games AS opp_pass_yards_allowed,
           dr.yards * 1.0 / dr.games AS opp_qb_run_yards_allowed
    FROM starters m
    JOIN off_avg o ON o.team = m.team
    JOIN def_avg d ON d.team = m.opponent
    JOIN def_pass dp ON dp.team = m.opponent
    JOIN def_run dr ON dr.team = m.opponent
    LEFT JOIN qb_pass qp ON qp.passer_id = m.qb_id
    LEFT JOIN qb_run qr ON qr.player_id = m.qb_id
    CROSS JOIN league_team lt CROSS JOIN league_pass lp CROSS JOIN league_run lr
),

-- Turn the rates into expected stats. A starter takes about 96% of his team's dropbacks,
-- because some games he gets hurt or benched
expected AS (
    SELECT r.*,
           0.96 * r.dropbacks
             * (r.opp_blitz_rate * (r.qb_blitz_yards + r.opp_blitz_yards - lp.blitz_yards)
                + (1 - r.opp_blitz_rate) * (r.qb_other_yards + r.opp_other_yards - lp.other_yards))
             * SQRT(r.line_factor) AS passing_yards,
           0.96 * (r.trips * lt.pass_tds_per_trip * r.rz_pass_rate / lt.rz_pass_rate + lt.far_pass_tds)
             * r.line_factor * SQRT(r.qb_td_rate / lp.td_rate) AS passing_tds,
           0.96 * r.dropbacks * (r.qb_int_rate + r.opp_int_rate - lp.int_rate) AS interceptions,
           r.qb_run_yards + r.opp_run_yards - lr.yards AS rushing_yards,
           -- half from his own record, half from the team's red zone runs and how many he takes
           (r.qb_run_tds + r.rz_runs * r.rz_qb_run_share * lr.tds / (lt.rz_runs * lt.rz_qb_run_share)) / 2 AS rushing_tds,
           -- the same for everyone, because past ones don't predict future ones
           lr.two_points, lr.fumbles_lost
    FROM rates r
    CROSS JOIN league_team lt CROSS JOIN league_pass lp CROSS JOIN league_run lr
)

-- Turn the expected stats into fantasy points
SELECT e.team,
       e.week,
       e.place || ' ' || e.opponent AS matchup,
       e.qb,
       ROUND(e.passing_yards * s.per_pass_yard
             + e.passing_tds * s.per_pass_td
             + e.interceptions * s.per_int
             + e.rushing_yards * s.per_rush_yard
             + e.rushing_tds * s.per_rush_td
             + e.two_points * s.per_two_point
             + e.fumbles_lost * s.per_fumble_lost, 2) AS predicted_points,
       ROUND(e.passing_yards, 2) AS passing_yards,
       ROUND(e.passing_tds, 4) AS passing_tds,
       ROUND(e.interceptions, 4) AS interceptions,
       ROUND(e.rushing_yards, 2) AS rushing_yards,
       ROUND(e.rushing_tds, 4) AS rushing_tds,
       ROUND(e.two_points, 4) AS two_point_conversions,
       ROUND(e.fumbles_lost, 4) AS fumbles_lost,
       ROUND(e.line_points, 1) AS expected_team_score,
       ROUND(e.real_trips, 2) AS red_zone_trips,
       ROUND(e.real_rz_pass_rate, 4) AS red_zone_pass_rate,
       ROUND(e.real_rz_qb_run_share, 4) AS red_zone_qb_run_share,
       ROUND(e.real_extra_dropbacks, 1) AS opp_extra_pass_plays_faced,
       ROUND(e.opp_pass_yards_allowed, 1) AS opp_pass_yards_allowed,
       ROUND(e.opp_qb_run_yards_allowed, 1) AS opp_qb_run_yards_allowed,
       ROUND(e.qb_int_rate, 4) AS int_rate,
       ROUND(e.qb_blitz_yards, 2) AS yards_per_dropback_blitzed,
       ROUND(e.qb_other_yards, 2) AS yards_per_dropback_not_blitzed,
       ROUND(e.opp_blitz_rate, 4) AS opp_blitz_rate,
       e.qb_id
FROM expected e
CROSS JOIN scoring s
ORDER BY predicted_points DESC, e.team;
