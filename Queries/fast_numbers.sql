-- Goal: which jersey numbers are the fastest?
-- Result: the ten numbers with the best average 40 time among players on rosters now. Needs 8 players with a time

SELECT 'No. ' || p.jersey_number AS name, COUNT(*) || ' players, fastest ' || p.last_name AS note,
       AVG(c.forty) AS value, MIN(c.forty) AS best      -- the MIN picks the player
FROM players p JOIN combine c ON c.pfr_id = p.pfr_id
WHERE c.forty IS NOT NULL AND p.jersey_number IS NOT NULL AND p.status NOT IN ('CUT', 'RET')
GROUP BY p.jersey_number HAVING COUNT(*) >= 8
ORDER BY value LIMIT 10;
