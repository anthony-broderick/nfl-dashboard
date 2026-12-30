-- Goal: which teams kneel the most?
-- Result: the ten teams with the most kneel-downs this season, and how many came right before halftime (equal kneels: alphabetical)

SELECT posteam AS team, COUNT(*) AS value, SUM(qtr = 2) AS before_half, (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM plays WHERE season_type = 'REG' AND play_type = 'qb_kneel'
GROUP BY posteam ORDER BY value DESC, team LIMIT 10;
