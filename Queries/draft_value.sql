-- Goal: which teams draft the best?
-- Result: one row per team. value = career value per pick compared with picks in the same class and round
--
-- Classes since 2016. Career value is Pro Football Reference's number (weighted approximate value). Leaves out the newest class

WITH picks AS (
    SELECT team, w_av - AVG(w_av) OVER (PARTITION BY season, round) AS extra
    FROM draft WHERE season BETWEEN 2016 AND (SELECT MAX(season) FROM seasons) - 1 AND w_av IS NOT NULL
)

SELECT team, COUNT(*) || ' picks' AS note, AVG(extra) AS value FROM picks GROUP BY team;
