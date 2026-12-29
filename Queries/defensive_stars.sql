-- Goal: which rounds do defensive stars come from?
-- Result: one row per round, with its share of the Pro Bowls by defenders drafted since 2010

SELECT 'Round ' || d.round AS name, 'most by ' || d.name AS note,
       SUM(d.probowls) * 1.0 / (SELECT SUM(probowls) FROM draft WHERE season >= 2010 AND category IN ('DL', 'LB', 'DB')) AS value,
       MAX(d.probowls) AS most      -- the MAX picks the player
FROM draft d WHERE d.season >= 2010 AND d.category IN ('DL', 'LB', 'DB') AND d.probowls > 0
GROUP BY d.round ORDER BY d.round;
