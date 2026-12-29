-- Goal: which teams came back from the most points down to win?
-- Result: the season's ten biggest comebacks, playoffs included

WITH plays_down AS (
    -- how far behind the winner was after each play
    SELECT p.game_id, p.qtr,
           CASE WHEN g.home_score > g.away_score THEN p.total_away_score - p.total_home_score
                ELSE p.total_home_score - p.total_away_score END AS deficit
    FROM plays p
    JOIN games g ON g.game_id = p.game_id
    WHERE g.home_score <> g.away_score
),
worst AS (
    SELECT game_id, MAX(deficit) AS deficit FROM plays_down GROUP BY game_id
),
moments AS (
    -- the latest time it was that bad
    SELECT w.game_id, w.deficit, MAX(d.qtr) AS qtr
    FROM worst w
    JOIN plays_down d ON d.game_id = w.game_id AND d.deficit = w.deficit
    WHERE w.deficit > 0
    GROUP BY w.game_id
)

SELECT CASE WHEN g.home_score > g.away_score THEN g.home_team ELSE g.away_team END AS team,
       CASE WHEN g.home_score > g.away_score THEN g.home_team ELSE g.away_team END AS name,
       m.deficit AS value,
       MAX(g.home_score, g.away_score) || '-' || MIN(g.home_score, g.away_score) || ' vs. '
         || CASE WHEN g.home_score > g.away_score THEN g.away_team ELSE g.home_team END
         || ', ' || CASE g.game_type WHEN 'REG' THEN 'Week ' || g.week WHEN 'WC' THEN 'wild card'
                         WHEN 'DIV' THEN 'divisional' WHEN 'CON' THEN 'conf. title' ELSE 'Super Bowl' END
         AS note,
       (SELECT MAX(week) FROM plays) AS last_week
FROM moments m
JOIN games g ON g.game_id = m.game_id
ORDER BY m.deficit DESC, m.qtr DESC, g.gameday DESC
LIMIT 10;
