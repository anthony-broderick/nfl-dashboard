-- Goal: who did each team draft after this season?
-- Result: one row per team and job, with how many of its picks in the first four rounds went there. Empty until the draft

SELECT team, season, CASE category WHEN 'QB' THEN 'qb' WHEN 'RB' THEN 'rb' WHEN 'WR' THEN 'wr' WHEN 'TE' THEN 'te' WHEN 'OL' THEN 'line' WHEN 'OG' THEN 'line'
            WHEN 'DL' THEN 'rush' WHEN 'LB' THEN 'run_defense' WHEN 'DB' THEN 'coverage' WHEN 'FS' THEN 'coverage' END AS job, COUNT(*) AS picks
FROM draft WHERE season > (SELECT MAX(season) FROM plays) AND round <= 4
GROUP BY team, job;
