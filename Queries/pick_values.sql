-- Goal: how fast does a draft pick lose value?
-- Result: one row per part of the draft, with average career value. Classes from 2010 until five seasons ago
--
-- Career value is Pro Football Reference's number (weighted approximate value)

SELECT CASE WHEN pick <= 5 THEN 'Picks 1 to 5' WHEN pick <= 10 THEN 'Picks 6 to 10' WHEN pick <= 20 THEN 'Picks 11 to 20'
            WHEN pick <= 32 THEN 'Picks 21 to 32' ELSE 'Round ' || round END AS name,
       COUNT(*) || ' picks' AS note, AVG(COALESCE(w_av, 0)) AS value
FROM draft WHERE season BETWEEN 2010 AND (SELECT MAX(season) FROM seasons) - 5
GROUP BY 1 ORDER BY MIN(pick);
