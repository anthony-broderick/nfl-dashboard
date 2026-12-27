-- Goal: which teams give their rookies the most playing time?
-- Result: one row per team, the one that plays the biggest share of its rookies first
--
-- Needs the player_snaps table, which make_insights.py makes from player_snaps.sql.

WITH roster AS (
    -- rookies on the team now, hurt ones included. Leaves out released and practice squad players
    SELECT team, MAX(last_week) AS last_week,
           AVG(season_share >= 0.25) AS regulars,
           AVG(snaps > 0) AS got_in
    FROM player_snaps
    WHERE rookie = 1 AND status IN ('ACT', 'INA', 'RES')
    GROUP BY team
),
usage AS (
    -- everyone's snaps for the team, so rookies who have since left count too
    SELECT s.team,
           SUM(CASE WHEN p.rookie = 1 THEN s.offense_snaps + s.defense_snaps ELSE 0 END)
               / SUM(s.offense_snaps + s.defense_snaps) AS all_snaps,
           SUM(CASE WHEN p.rookie = 1 THEN s.offense_snaps ELSE 0 END) / SUM(s.offense_snaps) AS offense,
           SUM(CASE WHEN p.rookie = 1 THEN s.defense_snaps ELSE 0 END) / SUM(s.defense_snaps) AS defense,
           SUM(CASE WHEN p.rookie = 1 THEN s.st_snaps ELSE 0 END) / SUM(s.st_snaps) AS special_teams
    FROM snaps s
    JOIN players p ON p.pfr_id = s.pfr_player_id
    GROUP BY s.team
)

SELECT u.team, r.last_week,
       ROUND(r.regulars, 4) AS regulars,
       ROUND(r.got_in, 4) AS got_in,
       ROUND(u.all_snaps, 4) AS all_snaps,
       ROUND(u.offense, 4) AS offense,
       ROUND(u.defense, 4) AS defense,
       ROUND(u.special_teams, 4) AS special_teams
FROM usage u
JOIN roster r ON r.team = u.team
ORDER BY r.regulars DESC, u.all_snaps DESC;
