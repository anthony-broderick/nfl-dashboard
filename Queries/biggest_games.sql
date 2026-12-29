-- Goal: what were the biggest fantasy games of the season?
-- Result: the ten best games by a quarterback, running back, receiver or tight end
--
-- Needs the fantasy table, which make_insights.py makes from fantasy_points.sql

SELECT player AS name, game_team AS team, points AS value,
       yards || ' yds, ' || tds || ' TD vs. ' || opponent || ', Wk ' || week AS note,
       (SELECT MAX(week) FROM fantasy) AS last_week
FROM fantasy
WHERE position <> 'K'
ORDER BY points DESC
LIMIT 10;
