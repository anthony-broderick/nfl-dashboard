-- Goal: who is the best team right now, and who is climbing?
-- Result: one row per team, with its rating now and three weeks ago
--
-- Rating = average point difference per game, plus how good its opponents are (their average difference).
-- The last three weeks count double. 0 is an average team

WITH sides AS (
    SELECT home_team AS team, away_team AS opponent, week, home_score - away_score AS margin
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, home_team, week, away_score - home_score
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
),
-- the same ranking twice: as of now, and as of three weeks ago
moments AS (SELECT MAX(week) AS until FROM sides UNION SELECT MAX(week) - 3 FROM sides),
strength AS (
    SELECT m.until, s.team, AVG(s.margin) AS margin FROM moments m JOIN sides s ON s.week <= m.until GROUP BY m.until, s.team
),
ratings AS (
    SELECT m.until, s.team, SUM((s.margin + o.margin) * CASE WHEN s.week > m.until - 3 THEN 2 ELSE 1 END)
                            / SUM(CASE WHEN s.week > m.until - 3 THEN 2.0 ELSE 1 END) AS rating
    FROM moments m JOIN sides s ON s.week <= m.until
    JOIN strength o ON o.until = m.until AND o.team = s.opponent
    GROUP BY m.until, s.team
),
placed AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY until ORDER BY rating DESC, team) AS place FROM ratings
)

SELECT n.team, n.rating AS value, n.place, o.place - n.place AS moved, (SELECT MAX(week) FROM sides) AS last_week,
       (SELECT SUM(margin > 0) || '-' || SUM(margin < 0) || CASE WHEN SUM(margin = 0) > 0 THEN '-' || SUM(margin = 0) ELSE '' END
        FROM sides s WHERE s.team = n.team) AS note
FROM placed n LEFT JOIN placed o ON o.team = n.team AND o.until = n.until - 3
WHERE n.until = (SELECT MAX(week) FROM sides)
ORDER BY n.place;
