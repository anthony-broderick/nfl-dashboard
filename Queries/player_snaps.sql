-- Goal: how much has each player been on the field, on his own side of the ball?
-- Result: one row per player on a roster this season, rookies who haven't played included
--
-- make_insights.py saves this as a temporary table, and the rookie queries start from it.

WITH
-- How many plays each team ran on offense and defense in each game: the player who was out
-- there the most, scaled up if even he missed some
team_games AS (
    SELECT game_id, team,
           ROUND(MAX(offense_snaps) / MAX(offense_pct)) AS offense,
           ROUND(MAX(defense_snaps) / MAX(defense_pct)) AS defense
    FROM snaps
    GROUP BY game_id, team
),
team_seasons AS (
    SELECT team, SUM(offense) AS offense, SUM(defense) AS defense
    FROM team_games
    GROUP BY team
),
player_seasons AS (
    SELECT s.pfr_player_id,
           SUM(s.offense_snaps + s.defense_snaps > 0) AS games,
           SUM(s.offense_snaps) AS offense,
           SUM(s.defense_snaps) AS defense,
           SUM(CASE WHEN s.offense_snaps + s.defense_snaps > 0 THEN g.offense END) AS team_offense,
           SUM(CASE WHEN s.offense_snaps + s.defense_snaps > 0 THEN g.defense END) AS team_defense
    FROM snaps s
    JOIN team_games g ON g.game_id = s.game_id AND g.team = s.team
    GROUP BY s.pfr_player_id
),
sides AS (
    SELECT *, position IN ('DL', 'LB', 'DB') AS on_defense FROM players
)

SELECT p.player_id,
       SUBSTR(p.full_name, 1, 1) || '.' || p.last_name AS player,
       p.team, p.position, p.rookie, p.status, p.draft_pick, p.draft_round,
       COALESCE(s.games, 0) AS games,
       COALESCE(CASE WHEN on_defense THEN s.defense ELSE s.offense END, 0) AS snaps,
       -- his share of the team's snaps in the games he played, and over the whole season
       COALESCE(CASE WHEN on_defense THEN s.defense / s.team_defense ELSE s.offense / s.team_offense END, 0) AS game_share,
       -- (never above 100%, which a player traded after a bye could reach)
       MIN(1, COALESCE(CASE WHEN on_defense THEN s.defense / t.defense ELSE s.offense / t.offense END, 0)) AS season_share,
       (SELECT MAX(week) FROM snaps) AS last_week
FROM sides p
JOIN team_seasons t ON t.team = p.team
LEFT JOIN player_seasons s ON s.pfr_player_id = p.pfr_id
WHERE p.position NOT IN ('K', 'P', 'LS');
