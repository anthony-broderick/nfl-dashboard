-- Goal: how safe is a lead?
-- Result: one row per size of lead, with how often the leader wins after each quarter this season

WITH ends AS (
    SELECT p.game_id, p.qtr, MAX(p.total_home_score) - MAX(p.total_away_score) AS lead
    FROM plays p WHERE p.season_type = 'REG' AND p.qtr <= 3 GROUP BY p.game_id, p.qtr
),
leads AS (
    SELECT e.qtr, ABS(e.lead) AS lead, CASE WHEN g.home_score = g.away_score THEN 0.5 ELSE (g.home_score > g.away_score) = (e.lead > 0) END AS won
    FROM ends e JOIN games g ON g.game_id = e.game_id WHERE e.lead <> 0 AND g.home_score IS NOT NULL
)

SELECT CASE WHEN lead <= 3 THEN '1 to 3' WHEN lead <= 7 THEN '4 to 7' WHEN lead <= 10 THEN '8 to 10'
            WHEN lead <= 14 THEN '11 to 14' ELSE '15 or more' END AS name,
       AVG(CASE WHEN qtr = 1 THEN won END) AS q1, AVG(CASE WHEN qtr = 2 THEN won END) AS q2, AVG(CASE WHEN qtr = 3 THEN won END) AS q3
FROM leads GROUP BY 1 ORDER BY MIN(lead);
