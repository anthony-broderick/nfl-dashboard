-- Goal: how do the best at each position do early and late, home and away, and against the toughest teams?
-- Result: one row per player or defense, with average fantasy points for each half of a split
--
-- Tough = a top 10 defense against his position, or for a defense, a top 10 team in quarterback points
-- Defenses start in Week 2, with our predictions. Needs the fantasy and all_results tables, which make_insights.py makes

WITH scores AS (
    SELECT f.position, f.player_id, f.player, f.team, f.week, f.opponent, f.points,
           g.home_team = f.game_team AS home
    FROM fantasy f JOIN games g ON g.game_id = f.game_id
    WHERE f.position <> 'K'
    UNION ALL
    SELECT 'DEF', r.team, NULL, r.team, r.week,
           CASE WHEN g.home_team = r.team THEN g.away_team ELSE g.home_team END, r.actual, g.home_team = r.team
    FROM all_results r
    JOIN games g ON g.season = (SELECT MAX(season) FROM games) AND g.week = r.week AND r.team IN (g.home_team, g.away_team)
    WHERE r.position = 'def'
),
-- how many points each team gives up to a position, and how many its quarterbacks score
rated AS (
    SELECT position, opponent, SUM(points) / COUNT(DISTINCT week) AS rating
    FROM scores WHERE position <> 'DEF' GROUP BY position, opponent
    UNION ALL
    SELECT 'DEF', game_team, -SUM(points) / COUNT(DISTINCT week) FROM fantasy WHERE position = 'QB' GROUP BY game_team
),
places AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY rating, opponent) AS place FROM rated
),
last AS (SELECT MAX(week) AS week FROM fantasy),
averages AS (
    SELECT s.position, s.player_id, s.player, s.team, AVG(s.points) AS average, COUNT(*) AS games,
           AVG(CASE WHEN s.week <= 9 THEN s.points END) AS early,
           AVG(CASE WHEN s.week > 9 THEN s.points END) AS late,
           AVG(CASE WHEN s.home THEN s.points END) AS home,
           AVG(CASE WHEN NOT s.home THEN s.points END) AS away,
           AVG(CASE WHEN p.place <= 10 THEN s.points END) AS tough,
           AVG(CASE WHEN p.place > 10 THEN s.points END) AS easy,
           AVG(CASE WHEN s.week > (SELECT week FROM last) - 3 AND (SELECT week FROM last) > 5 THEN s.points END) AS recent
    FROM scores s
    JOIN places p ON p.position = s.position AND p.opponent = s.opponent
    GROUP BY s.position, s.player_id
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY position ORDER BY average DESC, player_id) AS place
    FROM averages WHERE games * 2 >= (SELECT week FROM last)
)

SELECT *, (SELECT week FROM last) AS last_week
FROM ranked
WHERE place <= CASE position WHEN 'DEF' THEN 32 WHEN 'QB' THEN 24 WHEN 'TE' THEN 20 ELSE 28 END;
