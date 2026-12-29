-- Goal: do older teams win more?
-- Result: one row per team, with its average age (more snaps count more) and how often it wins

WITH ages AS (
    SELECT s.team, SUM((s.offense_snaps + s.defense_snaps)
                       * (julianday((SELECT MAX(season) FROM games) || '-09-01') - julianday(p.birth_date)) / 365.25)
                   / SUM(s.offense_snaps + s.defense_snaps) AS age
    FROM snaps s JOIN players p ON p.pfr_id = s.pfr_player_id
    WHERE p.birth_date IS NOT NULL GROUP BY s.team
),
sides AS (
    SELECT home_team AS team, week, home_score > away_score AS won FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
    UNION ALL
    SELECT away_team, week, away_score > home_score FROM games
    WHERE season = (SELECT MAX(season) FROM games) AND game_type = 'REG' AND home_score IS NOT NULL
)

SELECT s.team, MAX(s.week) AS last_week, a.age, AVG(s.won) AS win_rate
FROM sides s JOIN ages a ON a.team = s.team GROUP BY s.team;
