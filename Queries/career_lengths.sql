-- Goal: which positions last the longest?
-- Result: one row per position, with the average seasons from first to last for players who started 2005 to 2014
--
-- Only players who lasted at least two seasons

WITH careers AS (
    SELECT CASE WHEN position IN ('OT', 'G', 'C', 'OL') THEN 'Offensive line' WHEN position IN ('DE', 'DT', 'NT', 'DL') THEN 'Defensive line'
            WHEN position IN ('LB', 'OLB', 'ILB', 'MLB') THEN 'Linebackers' WHEN position IN ('CB', 'DB', 'S', 'FS', 'SS', 'SAF') THEN 'Defensive backs'
            WHEN position = 'QB' THEN 'Quarterbacks' WHEN position = 'RB' THEN 'Running backs' WHEN position = 'WR' THEN 'Receivers'
            WHEN position = 'TE' THEN 'Tight ends' WHEN position = 'K' THEN 'Kickers' WHEN position = 'P' THEN 'Punters' END AS name,
           last_season - rookie_season + 1 AS seasons
    FROM people WHERE rookie_season BETWEEN 2005 AND 2014 AND last_season > rookie_season
)

SELECT name, COUNT(*) || ' players' AS note, AVG(seasons) AS value
FROM careers WHERE name IS NOT NULL GROUP BY name ORDER BY value DESC;
