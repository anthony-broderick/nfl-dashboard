-- Goal: who is heating up, and who is cooling off?
-- Result: the ten biggest risers and ten biggest fallers. value = points per game in the last three weeks minus before
--
-- Only players who average at least 8 points or did before. Needs the fantasy table (see fantasy_points.sql)

WITH last AS (SELECT MAX(week) AS week FROM fantasy),
changes AS (
    SELECT team, position, player, player_id,
           AVG(CASE WHEN week > (SELECT week FROM last) - 3 THEN points END)
             - AVG(CASE WHEN week <= (SELECT week FROM last) - 3 THEN points END) AS value,
           SUM(week > (SELECT week FROM last) - 3) AS recent_games,
           SUM(week <= (SELECT week FROM last) - 3) AS older_games,
           MAX(AVG(CASE WHEN week > (SELECT week FROM last) - 3 THEN points END),
               AVG(CASE WHEN week <= (SELECT week FROM last) - 3 THEN points END)) AS best
    FROM fantasy WHERE position <> 'K'
    GROUP BY player_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY value DESC) AS up, ROW_NUMBER() OVER (ORDER BY value) AS down
    FROM changes WHERE recent_games >= 2 AND older_games >= 3 AND best >= 8
)

SELECT team, player || ', ' || position AS note, value, (SELECT week FROM last) AS last_week
FROM ranked WHERE up <= 10 OR down <= 10;
