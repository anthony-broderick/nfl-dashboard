-- Goal: did a new head coach help?
-- Result: one row per team whose coach this season isn't the one who finished last season, with both seasons' numbers

WITH sides AS (
    SELECT season, week, home_team AS team, home_coach AS coach, home_score AS scored, away_score AS allowed FROM game_history WHERE game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT season, week, away_team, away_coach, away_score, home_score FROM game_history WHERE game_type = 'REG' AND home_score IS NOT NULL
),
last AS (SELECT MAX(season) AS season FROM sides),
-- the coach of last season's final game and of this season's first one
coaches AS (
    SELECT team, MAX(week) AS week, coach AS old_coach FROM sides WHERE season = (SELECT season FROM last) - 1 GROUP BY team
),
starters AS (
    SELECT team, MIN(week) AS week, coach AS new_coach FROM sides WHERE season = (SELECT season FROM last) GROUP BY team
)

SELECT s.team, n.new_coach, substr(n.new_coach, 1, 1) || '.' || substr(n.new_coach, instr(n.new_coach, ' ') + 1) AS player, (SELECT season FROM last) AS season,
       (SELECT MAX(week) FROM sides WHERE season = (SELECT season FROM last)) AS last_week,
       AVG(CASE WHEN s.season < l.season THEN (scored > allowed) + (scored = allowed) / 2.0 END) AS wins_before,
       AVG(CASE WHEN s.season = l.season THEN (scored > allowed) + (scored = allowed) / 2.0 END) AS wins_now,
       AVG(CASE WHEN s.season < l.season THEN allowed END) AS allowed_before,
       AVG(CASE WHEN s.season = l.season THEN allowed END) AS allowed_now
FROM sides s JOIN last l ON s.season >= l.season - 1
JOIN coaches c ON c.team = s.team JOIN starters n ON n.team = s.team
WHERE c.old_coach <> n.new_coach GROUP BY s.team;
