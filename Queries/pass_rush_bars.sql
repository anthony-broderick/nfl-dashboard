-- Goal: which pass rushers bother quarterbacks the most?
-- Result: the ten defenders with the most pressures, with their sacks and hits
--
-- Needs the defender_games table, which make_insights.py makes from defender_games.sql

SELECT player AS name, team, CAST(SUM(sacks) AS TEXT) || ' sacks, ' || SUM(qb_hits) || ' hits' AS note, SUM(pressures) AS value,
       (SELECT MAX(week) FROM defender_games) AS last_week
FROM defender_games GROUP BY player_id ORDER BY value DESC, SUM(sacks) DESC LIMIT 10;
