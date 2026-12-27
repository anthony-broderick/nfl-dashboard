-- Goal: predict each defense's fantasy points for the next week that has games left
-- Result: one row per team playing that week, best prediction first
--
-- Every prediction uses only games from BEFORE the target week.
-- "Blending" below means adding some league-average plays to a team's real plays,
-- so a small sample can't produce an extreme rate. Bigger number = trust the team less.
-- The blend sizes were picked by testing on the 2022-2024 seasons.

WITH
-- ===== DEFAULT SCORING =====
-- The website lets people change these, so the chart does its own math with the
-- expected stats below. If you change a default here, change it in Tableau and def.html too
scoring AS (
    SELECT 1.0 AS per_sack, 2.0 AS per_int, 2.0 AS per_fumble,
           6.0 AS per_td, 2.0 AS per_safety, 2.0 AS per_block,
           2.0 AS per_xp_return,      -- returning the other team's extra point or 2-point try
           -- points allowed
           10.0 AS allow_0, 7.0 AS allow_1_6, 4.0 AS allow_7_13, 1.0 AS allow_14_20,
           0.0 AS allow_21_27, -1.0 AS allow_28_34, -4.0 AS allow_35_up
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

-- One row per team per game, so each game appears twice (once for each defense).
-- A positive spread_line means the home team is favored by that much, so
-- (total - spread) / 2 is what the betting line expects the AWAY team to score
team_games AS (
    SELECT season, week, game_id, home_team AS team, away_team AS opponent, 'vs' AS place,
           away_score AS allowed, (total_line - spread_line) / 2.0 AS line_points
    FROM games WHERE game_type = 'REG'
    UNION ALL
    SELECT season, week, game_id, away_team, home_team, '@',
           home_score, (total_line + spread_line) / 2.0
    FROM games WHERE game_type = 'REG'
),

-- Finished games only
allowed_history AS (
    SELECT * FROM team_games WHERE allowed IS NOT NULL
),

-- This season's plays from before the target week.
-- LEFT JOIN keeps plays FTN hasn't charted yet; their "blitzed" is NULL
past_plays AS (
    SELECT p.*,
           CASE WHEN p.qb_dropback = 1 AND f.n_blitzers IS NOT NULL
                THEN f.n_blitzers > 0 END AS blitzed
    FROM plays p
    JOIN target t ON t.season = p.season AND p.week < t.week
    LEFT JOIN ftn_charting f ON f.game_id = p.game_id AND f.play_id = p.play_id
    WHERE p.season_type = 'REG'
),

-- Totals for each defense
def_totals AS (
    SELECT defteam AS team,
           COUNT(DISTINCT game_id) AS games,
           SUM(qb_dropback) AS dropbacks,
           SUM(interception) AS ints,
           COUNT(blitzed) AS charted,
           SUM(blitzed) AS blitzes,
           SUM(CASE WHEN blitzed = 1 THEN sack ELSE 0 END) AS blitz_sacks,
           SUM(CASE WHEN blitzed = 0 THEN sack ELSE 0 END) AS other_sacks
    FROM past_plays GROUP BY defteam
),

-- The same totals for each offense: what it gives up
off_totals AS (
    SELECT posteam AS team,
           COUNT(DISTINCT game_id) AS games,
           SUM(qb_dropback) AS dropbacks,
           SUM(interception) AS ints,
           COUNT(blitzed) AS charted,
           SUM(blitzed) AS blitzes,
           SUM(CASE WHEN blitzed = 1 THEN sack ELSE 0 END) AS blitz_sacks,
           SUM(CASE WHEN blitzed = 0 THEN sack ELSE 0 END) AS other_sacks
    FROM past_plays GROUP BY posteam
),

-- Touchdowns by a defense or special teams, credited to the team that scored.
-- On kicks either side can score one; otherwise only the defense can
dst_tds AS (
    SELECT td_team AS team, COUNT(*) AS tds
    FROM past_plays
    WHERE touchdown = 1
      AND (td_team = defteam OR play_type IN ('kickoff', 'punt', 'field_goal', 'extra_point'))
    GROUP BY td_team
),

-- Fumbles recovered from the other team
recoveries AS (
    SELECT COUNT(*) AS total
    FROM past_plays
    WHERE fumble_lost = 1
      AND fumble_recovery_1_team <> fumbled_1_team
      AND (fumble_recovery_1_team = defteam
           OR play_type IN ('kickoff', 'punt', 'field_goal', 'extra_point'))
),

-- Safeties, blocked kicks (punts, field goals and extra points) and returned extra points
rare_plays AS (
    SELECT SUM(safety = 1) AS safeties,
           SUM(COALESCE(punt_blocked, 0) = 1
               OR COALESCE(field_goal_result, '') = 'blocked'
               OR COALESCE(extra_point_result, '') = 'blocked') AS blocks,
           SUM(COALESCE(defensive_two_point_conv, 0)) AS xp_returns
    FROM past_plays
),

-- League averages, used for blending
league AS (
    SELECT SUM(d.dropbacks) * 1.0 / SUM(d.games) AS dropbacks_per_game,
           SUM(d.ints) * 1.0 / SUM(d.dropbacks) AS int_rate,
           SUM(d.blitzes) * 1.0 / SUM(d.charted) AS blitz_rate,
           SUM(d.blitz_sacks) * 1.0 / SUM(d.blitzes) AS blitz_sack_rate,
           SUM(d.other_sacks) * 1.0 / SUM(d.charted - d.blitzes) AS other_sack_rate,
           (SELECT total FROM recoveries) * 1.0 / SUM(d.games) AS recoveries_per_game,
           (SELECT SUM(tds) FROM dst_tds) * 1.0 / SUM(d.games) AS tds_per_game,
           (SELECT safeties FROM rare_plays) * 1.0 / SUM(d.games) AS safeties_per_game,
           (SELECT blocks FROM rare_plays) * 1.0 / SUM(d.games) AS blocks_per_game,
           (SELECT xp_returns FROM rare_plays) * 1.0 / SUM(d.games) AS xp_returns_per_game
    FROM def_totals d
),

-- Each team's rates after blending
def_rates AS (
    SELECT d.team,
           (d.dropbacks + 3 * l.dropbacks_per_game) / (d.games + 3) AS dropbacks,
           (d.ints + 800 * l.int_rate) / (d.dropbacks + 800) AS int_rate,
           (d.blitzes + 50 * l.blitz_rate) / (d.charted + 50) AS blitz_rate,
           (d.blitz_sacks + 120 * l.blitz_sack_rate) / (d.blitzes + 120) AS blitz_sack_rate,
           (d.other_sacks + 280 * l.other_sack_rate) / (d.charted - d.blitzes + 280) AS other_sack_rate,
           (COALESCE(s.tds, 0) + 50 * l.tds_per_game) / (d.games + 50) AS tds
    FROM def_totals d
    CROSS JOIN league l
    LEFT JOIN dst_tds s ON s.team = d.team
),
off_rates AS (
    SELECT o.team,
           (o.dropbacks + 3 * l.dropbacks_per_game) / (o.games + 3) AS dropbacks,
           (o.ints + 800 * l.int_rate) / (o.dropbacks + 800) AS int_rate,
           (o.blitz_sacks + 120 * l.blitz_sack_rate) / (o.blitzes + 120) AS blitz_sack_rate,
           (o.other_sacks + 280 * l.other_sack_rate) / (o.charted - o.blitzes + 280) AS other_sack_rate
    FROM off_totals o
    CROSS JOIN league l
),

-- The matchups to predict, with the points the opponent is expected to score.
-- If there is no betting line yet, average what this defense allows and the opponent scores
matchups AS (
    SELECT g.team, g.opponent, g.place, g.week, g.season,
           COALESCE(g.line_points,
               ((SELECT AVG(h.allowed) FROM allowed_history h
                 WHERE h.team = g.team AND h.season = g.season AND h.week < g.week)
              + (SELECT AVG(h.allowed) FROM allowed_history h
                 WHERE h.opponent = g.opponent AND h.season = g.season AND h.week < g.week)) / 2.0
           ) AS opp_points
    FROM team_games g
    JOIN target t ON t.season = g.season AND t.week = g.week
),

-- For each matchup, number the past games by how close their expected score was (1 = closest)
similar_games AS (
    SELECT m.team, h.allowed,
           ROW_NUMBER() OVER (
               PARTITION BY m.team
               ORDER BY ABS(h.line_points - m.opp_points), h.season DESC, h.week DESC, h.team
           ) AS closeness
    FROM matchups m
    JOIN allowed_history h ON h.season < m.season
    WHERE h.line_points IS NOT NULL
),

-- How often each points-allowed tier happened in the 200 closest games.
-- (allowed = 0) is 1 when true and 0 when false, so its average is a chance
allowed_chances AS (
    SELECT team,
           AVG(allowed = 0) AS chance_0,
           AVG(allowed BETWEEN 1 AND 6) AS chance_1_6,
           AVG(allowed BETWEEN 7 AND 13) AS chance_7_13,
           AVG(allowed BETWEEN 14 AND 20) AS chance_14_20,
           AVG(allowed BETWEEN 21 AND 27) AS chance_21_27,
           AVG(allowed BETWEEN 28 AND 34) AS chance_28_34,
           AVG(allowed >= 35) AS chance_35_up
    FROM similar_games
    WHERE closeness <= 200
    GROUP BY team
),

-- Put each defense next to its opponent. "Defense + opponent - league average" means
-- two average teams give an average result, and each side can push it up or down
expected AS (
    SELECT m.*, d.blitz_rate,
           d.blitz_sack_rate, d.other_sack_rate,
           o.blitz_sack_rate AS opp_blitz_sack_rate, o.other_sack_rate AS opp_other_sack_rate,
           d.dropbacks + o.dropbacks - l.dropbacks_per_game AS dropbacks,
           d.blitz_rate * (d.blitz_sack_rate + o.blitz_sack_rate - l.blitz_sack_rate)
             + (1 - d.blitz_rate) * (d.other_sack_rate + o.other_sack_rate - l.other_sack_rate) AS sack_rate,
           d.int_rate + o.int_rate - l.int_rate AS int_rate,
           -- the same for every team, because past ones don't predict future ones
           l.recoveries_per_game AS fumbles,
           l.safeties_per_game AS safeties,
           l.blocks_per_game AS blocks,
           l.xp_returns_per_game AS xp_returns,
           d.tds,
           a.chance_0, a.chance_1_6, a.chance_7_13, a.chance_14_20,
           a.chance_21_27, a.chance_28_34, a.chance_35_up
    FROM matchups m
    JOIN def_rates d ON d.team = m.team
    JOIN off_rates o ON o.team = m.opponent
    JOIN allowed_chances a ON a.team = m.team
    CROSS JOIN league l
)

-- Turn the expected stats into fantasy points
SELECT e.team,
       e.week,
       e.place || ' ' || e.opponent AS matchup,
       ROUND(e.sack_rate * e.dropbacks * s.per_sack
             + e.int_rate * e.dropbacks * s.per_int
             + e.fumbles * s.per_fumble
             + e.tds * s.per_td
             + e.safeties * s.per_safety
             + e.blocks * s.per_block
             + e.xp_returns * s.per_xp_return
             + e.chance_0 * s.allow_0
             + e.chance_1_6 * s.allow_1_6
             + e.chance_7_13 * s.allow_7_13
             + e.chance_14_20 * s.allow_14_20
             + e.chance_21_27 * s.allow_21_27
             + e.chance_28_34 * s.allow_28_34
             + e.chance_35_up * s.allow_35_up, 2) AS predicted_points,
       ROUND(e.sack_rate * e.dropbacks, 4) AS sacks,
       ROUND(e.int_rate * e.dropbacks, 4) AS interceptions,
       ROUND(e.fumbles, 4) AS fumble_recoveries,
       ROUND(e.tds, 4) AS touchdowns,
       ROUND(e.safeties, 4) AS safeties,
       ROUND(e.blocks, 4) AS blocked_kicks,
       ROUND(e.opp_points, 1) AS opp_expected_score,
       ROUND(e.chance_0, 4) AS chance_0,
       ROUND(e.chance_1_6, 4) AS chance_1_6,
       ROUND(e.chance_7_13, 4) AS chance_7_13,
       ROUND(e.chance_14_20, 4) AS chance_14_20,
       ROUND(e.chance_21_27, 4) AS chance_21_27,
       ROUND(e.chance_28_34, 4) AS chance_28_34,
       ROUND(e.chance_35_up, 4) AS chance_35_up,
       ROUND(e.blitz_rate, 4) AS blitz_rate,
       ROUND(e.blitz_sack_rate, 4) AS sack_rate_blitz,
       ROUND(e.other_sack_rate, 4) AS sack_rate_no_blitz,
       ROUND(e.opp_blitz_sack_rate, 4) AS opp_sacked_rate_blitz,
       ROUND(e.opp_other_sack_rate, 4) AS opp_sacked_rate_no_blitz,
       ROUND(e.xp_returns, 4) AS extra_points_returned
FROM expected e
CROSS JOIN scoring s
ORDER BY predicted_points DESC, e.team;
