-- Goal: do scores and upsets change as the season goes on?
-- Result: one row per part of the regular season since 1999: points per game, and how often the underdog wins

SELECT CASE WHEN week >= 16 THEN 'Week 16 and later' ELSE 'Weeks ' || ((week - 1) / 3 * 3 + 1) || ' to ' || ((week - 1) / 3 * 3 + 3) END AS name,
       COUNT(*) || ' games' AS note, AVG(home_score + away_score) AS points,
       AVG(CASE WHEN spread_line <> 0 AND home_score <> away_score THEN (home_score > away_score) <> (spread_line > 0) END) AS upsets
FROM game_history WHERE game_type = 'REG' AND home_score IS NOT NULL
GROUP BY MIN((week - 1) / 3, 5) ORDER BY MIN(week);
