-- Goal: which quarterbacks are better than last season?
-- Result: one row per quarterback with six games in both seasons, with his points added per game (EPA)

SELECT n.player_name AS player, n.team, n.season, (SELECT MAX(week) FROM player_games) AS last_week, o.epa / o.games AS before, n.epa / n.games AS now
FROM seasons n JOIN seasons o ON o.player_id = n.player_id AND o.season = n.season - 1
WHERE n.season = (SELECT MAX(season) FROM seasons) AND n.position = 'QB' AND n.games >= 6 AND o.games >= 6;
