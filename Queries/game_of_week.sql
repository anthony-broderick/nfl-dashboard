-- Goal: which game is the best one to watch each week?
-- Result: one row per game this season, playoffs included, rank 1 = game of the week
--
-- Score = how good both teams are together, minus how lopsided the betting line is.
-- Both parts are in points: a team's average margin per game from its plays (EPA on
-- offense minus EPA allowed), and the point spread. Only earlier weeks count, so a
-- pick never changes after the game. In Week 1 only the spread counts.
-- A game without a line yet uses the gap between the two teams instead.

WITH season AS (
    SELECT MAX(season) AS season FROM plays
),
team_weeks AS (
    SELECT posteam AS team, week, SUM(epa) AS points
    FROM plays WHERE play_type IN ('run', 'pass') AND epa IS NOT NULL
      AND season = (SELECT season FROM season)
    GROUP BY posteam, week
    UNION ALL
    SELECT defteam, week, -SUM(epa)
    FROM plays WHERE play_type IN ('run', 'pass') AND epa IS NOT NULL
      AND season = (SELECT season FROM season)
    GROUP BY defteam, week
),
strength AS (
    SELECT g.game_id, t.team, SUM(t.points) / COUNT(DISTINCT t.week) AS margin
    FROM games g
    JOIN team_weeks t ON t.team IN (g.home_team, g.away_team) AND t.week < g.week
    WHERE g.season = (SELECT season FROM season)
    GROUP BY g.game_id, t.team
),
scored AS (
    SELECT g.week, g.gameday, g.game_id, g.away_team, g.home_team, g.spread_line, g.away_score, g.home_score, g.game_type,
           g.away_qb_id, g.home_qb_id,
           COALESCE(a.margin, 0) AS away_margin, COALESCE(h.margin, 0) AS home_margin,
           COALESCE(a.margin, 0) + COALESCE(h.margin, 0)
             - COALESCE(ABS(g.spread_line), ABS(COALESCE(a.margin, 0) - COALESCE(h.margin, 0))) AS score
    FROM games g
    LEFT JOIN strength a ON a.game_id = g.game_id AND a.team = g.away_team
    LEFT JOIN strength h ON h.game_id = g.game_id AND h.team = g.home_team
    WHERE g.season = (SELECT season FROM season)
)

SELECT week, gameday, game_id, away_team, home_team, spread_line, away_score, home_score, game_type, away_qb_id, home_qb_id,
       ROUND(away_margin, 1) AS away_margin, ROUND(home_margin, 1) AS home_margin, ROUND(score, 1) AS score,
       ROW_NUMBER() OVER (PARTITION BY week ORDER BY score DESC, game_id) AS rank
FROM scored
ORDER BY week, rank;
