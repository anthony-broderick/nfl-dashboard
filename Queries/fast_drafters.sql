-- Goal: which teams draft for speed?
-- Result: one row per team: how much faster its last ten draft classes ran than others at the same position, in hundredths

WITH times AS (
    SELECT d.team, c.forty, AVG(c.forty) OVER (PARTITION BY c.position) AS usual
    FROM draft d JOIN combine c ON c.season = d.season AND c.pfr_id = (SELECT pfr_id FROM people p WHERE p.player_id = d.player_id)
    WHERE c.forty IS NOT NULL AND d.season > (SELECT MAX(season) FROM draft) - 10
)

SELECT team, COUNT(*) || ' picks' AS note, AVG(usual - forty) * 100 AS value FROM times GROUP BY team;
