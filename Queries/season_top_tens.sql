-- Goal: who are the season's ten best at each position, and who is climbing?
-- Result: one row per player in a top ten. moved = places gained in the last three weeks (negative = lost)
--
-- Needs the fantasy and defender_games tables, which make_insights.py makes

WITH scores AS (
    SELECT position AS position_group, player_id, player, team, week, points FROM fantasy WHERE position <> 'K'
    UNION ALL
    SELECT position_group, player_id, player, team, week, score FROM defender_games
),
last AS (
    SELECT MAX(week) AS week FROM fantasy
),
totals AS (
    SELECT position_group, player_id, player, team, COUNT(*) AS games,
           SUM(points) AS total,
           SUM(CASE WHEN week <= (SELECT week FROM last) - 3 THEN points ELSE 0 END) AS old_total
    FROM scores
    GROUP BY position_group, player_id
),
ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (PARTITION BY position_group ORDER BY total DESC, player_id) AS place,
           ROW_NUMBER() OVER (PARTITION BY position_group ORDER BY old_total DESC, player_id) AS old_place
    FROM totals
)

SELECT position_group, place, player AS name, team,
       ROUND(total, 1) AS value,
       printf('%.1f a game', total * 1.0 / games) AS note,
       CASE WHEN (SELECT week FROM last) > 3 THEN old_place - place ELSE 0 END AS moved,
       (SELECT week FROM last) AS last_week
FROM ranked
WHERE place <= 10
ORDER BY position_group, place;
