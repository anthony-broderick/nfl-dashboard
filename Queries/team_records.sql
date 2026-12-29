-- Goal: who wins the close ones, and who beats good teams?
-- Result: one row per team. Close = decided by 8 points or fewer. Good team = one with more wins than losses

WITH sides AS (
    SELECT home_team AS team, away_team AS opponent, week, home_score - away_score AS margin
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, home_team, week, away_score - home_score
    FROM games WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
),
records AS (
    SELECT team, SUM(margin > 0) AS wins, SUM(margin < 0) AS losses, AVG(margin) AS margin FROM sides GROUP BY team
)

SELECT s.team, MAX(s.week) AS last_week, r.wins, r.losses, r.margin,
       r.wins * 1.0 / (r.wins + r.losses) AS win_rate,
       SUM(ABS(s.margin) <= 8 AND s.margin > 0) AS close_wins, SUM(ABS(s.margin) <= 8 AND s.margin < 0) AS close_losses,
       SUM(o.wins > o.losses AND s.margin > 0) AS good_wins, SUM(o.wins > o.losses AND s.margin < 0) AS good_losses,
       AVG(CASE WHEN s.week <= 4 THEN s.margin END) AS first_four, AVG(CASE WHEN s.week > 4 THEN s.margin END) AS since
FROM sides s
JOIN records r ON r.team = s.team
JOIN records o ON o.team = s.opponent
GROUP BY s.team;
