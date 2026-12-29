-- Goal: when do tight ends break out?
-- Result: one row per year in the league, with average receiving yards per game since 2010

SELECT CASE WHEN s.season - p.rookie_season >= 9 THEN 'Year 10 or later' ELSE 'Year ' || (s.season - p.rookie_season + 1) END AS name,
       COUNT(*) || ' tight ends' AS note, SUM(s.receiving_yards) * 1.0 / SUM(s.games) AS value
FROM seasons s JOIN people p ON p.player_id = s.player_id
WHERE s.position = 'TE' AND s.season >= p.rookie_season AND s.receiving_yards > 0
GROUP BY MIN(s.season - p.rookie_season, 9) ORDER BY MIN(s.season - p.rookie_season);
