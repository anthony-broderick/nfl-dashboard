-- Goal: how big is each position?
-- Result: one row per position, with average weight and height this season

SELECT CASE WHEN position = 'QB' THEN 'Quarterbacks' WHEN position = 'RB' THEN 'Running backs' WHEN position = 'WR' THEN 'Receivers'
            WHEN position = 'TE' THEN 'Tight ends' WHEN position = 'OL' THEN 'Offensive line' WHEN position = 'DL' THEN 'Defensive line'
            WHEN position = 'LB' THEN 'Linebackers' WHEN position = 'DB' THEN 'Defensive backs' WHEN position = 'K' THEN 'Kickers' END AS name,
       (CAST(ROUND(AVG(height)) AS INTEGER) / 12) || ' feet ' || (CAST(ROUND(AVG(height)) AS INTEGER) % 12) || ' tall' AS note, AVG(weight) AS value
FROM players WHERE position IN ('QB', 'RB', 'WR', 'TE', 'OL', 'DL', 'LB', 'DB', 'K') AND height > 0 AND weight > 0
GROUP BY position ORDER BY value DESC;
