-- Goal: is it worth paying for the best kicker?
-- Result: points per game this season for the best kicker, the last one a 12-team league starts, and the best one left over
--
-- Needs the season_predictions table

SELECT CASE place_before WHEN 1 THEN 'The best' WHEN 6 THEN 'No. 6' WHEN 12 THEN 'No. 12, the last starter' ELSE 'No. 13, free to pick up' END AS name,
       player AS note, before AS value, team
FROM season_predictions WHERE position = 'K' AND place_before IN (1, 6, 12, 13) ORDER BY place_before;
