-- Goal: what did each team draft?
-- Result: one row per team, with the newest class counted by position

SELECT team, season, COUNT(*) AS total,
       NULLIF(SUM(category = 'QB'), 0) AS qb, NULLIF(SUM(category = 'RB'), 0) AS rb, NULLIF(SUM(category = 'WR'), 0) AS wr,
       NULLIF(SUM(category = 'TE'), 0) AS te, NULLIF(SUM(category IN ('OL', 'OG')), 0) AS ol, NULLIF(SUM(category = 'DL'), 0) AS dl,
       NULLIF(SUM(category = 'LB'), 0) AS lb, NULLIF(SUM(category IN ('DB', 'FS')), 0) AS db
FROM draft WHERE season = (SELECT MAX(season) FROM draft)
GROUP BY team ORDER BY total DESC, team;
