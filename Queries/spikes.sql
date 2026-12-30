-- Goal: which teams spike the ball the most?
-- Result: the ten teams with the most spikes this season, and how many came right before halftime (equal spikes: alphabetical)

SELECT posteam AS team, COUNT(*) AS value, SUM(qtr = 2) AS before_half, (SELECT MAX(week) FROM plays WHERE season_type = 'REG') AS last_week
FROM plays WHERE season_type = 'REG' AND play_type = 'qb_spike'
GROUP BY posteam ORDER BY value DESC, team LIMIT 10;
