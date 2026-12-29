-- Goal: how do the stars of the two Super Bowl teams compare?
-- Result: the best back, receiver, tight end and pass rusher of each team. Empty until both teams are known
--
-- Needs the fantasy and defender_games tables

WITH teams AS (
    SELECT away_team AS team, 'away' AS side FROM games WHERE game_type = 'SB' AND season = (SELECT MAX(season) FROM games)
    UNION ALL SELECT home_team, 'home' FROM games WHERE game_type = 'SB' AND season = (SELECT MAX(season) FROM games)
),
stars AS (
    SELECT f.position, t.side, t.team, f.player AS name, COUNT(*) AS games, SUM(f.points) AS total, AVG(f.points) AS points, AVG(f.yards) AS yards,
           SUM(f.tds) AS tds, MAX(f.points) AS best, NULL AS sacks, NULL AS hits, NULL AS pressures
    FROM fantasy f JOIN teams t ON t.team = f.team WHERE f.position IN ('RB', 'WR', 'TE') GROUP BY f.player_id
    UNION ALL
    SELECT 'PR', t.side, t.team, d.player, COUNT(*), SUM(d.pressures), NULL, NULL, NULL, NULL, SUM(d.sacks), SUM(d.qb_hits), SUM(d.pressures)
    FROM defender_games d JOIN teams t ON t.team = d.team GROUP BY d.player_id
)

SELECT *, ROW_NUMBER() OVER (PARTITION BY position, side ORDER BY total DESC, name) AS place FROM stars ORDER BY position, side, place;
