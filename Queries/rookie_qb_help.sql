-- Goal: how much help do the newest rookie quarterbacks get?
-- Result: one row per team that drafted a quarterback in the newest draft's first five rounds: his line and his catchers this season
--
-- Needs the fantasy table

SELECT d.team, substr(d.name, 1, 1) || '.' || substr(d.name, instr(d.name, ' ') + 1) AS player, d.season, (SELECT MAX(week) FROM fantasy) AS last_week,
       (SELECT AVG(COALESCE(sack, 0) = 1 OR COALESCE(qb_hit, 0) = 1) FROM plays WHERE posteam = d.team AND qb_dropback = 1 AND season_type = 'REG') AS hit,
       (SELECT SUM(points) / COUNT(DISTINCT week) FROM fantasy WHERE game_team = d.team AND position IN ('WR', 'TE')) AS catchers
FROM draft d WHERE d.season = (SELECT MAX(season) FROM draft) AND d.category = 'QB' AND d.round <= 5;
