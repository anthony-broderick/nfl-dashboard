-- Goal: which kickers get the long tries, and which ones make more than they should?
-- Result: one row per kicker with enough tries to judge
--
-- Expected = how often the whole league has made kicks from about that far since 2023

WITH tries AS (
    SELECT *, MIN(MAX(kick_distance, 20), 60) / 5 AS distance_group, field_goal_result = 'made' AS made
    FROM kicks
    WHERE field_goal_result IS NOT NULL AND kick_distance IS NOT NULL
),
league AS (
    SELECT distance_group, AVG(made) AS expected FROM tries GROUP BY distance_group
),
season AS (
    SELECT t.*, l.expected
    FROM tries t
    JOIN league l ON l.distance_group = t.distance_group
    WHERE t.season = (SELECT MAX(season) FROM kicks)
)

SELECT kicker_player_name AS player,
       posteam AS team,            -- SQLite takes this from the MAX(week) row
       MAX(week) AS his_last_week,
       (SELECT MAX(week) FROM season) AS last_week,
       COUNT(*) AS tries,
       ROUND(AVG(kick_distance), 2) AS distance,
       ROUND(AVG(made) - AVG(expected), 4) AS over_expected
FROM season
GROUP BY kicker_player_id
HAVING COUNT(*) >= (SELECT MAX(week) FROM season)      -- about one a week
ORDER BY over_expected DESC;
