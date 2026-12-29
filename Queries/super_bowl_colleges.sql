-- Goal: which colleges have the most players in the Super Bowl?
-- Result: the ten colleges with the most players on the two teams who played this season. Empty until both teams are known

WITH teams AS (
    SELECT home_team AS team FROM games WHERE game_type = 'SB' AND season = (SELECT MAX(season) FROM games)
    UNION ALL SELECT away_team FROM games WHERE game_type = 'SB' AND season = (SELECT MAX(season) FROM games)
),
men AS (
    SELECT DISTINCT p.player_id, p.full_name, p.team, CASE WHEN instr(p.college, ';') THEN substr(p.college, 1, instr(p.college, ';') - 1) ELSE p.college END AS college,
           (SELECT SUM(offense_snaps + defense_snaps) FROM snaps s WHERE s.pfr_player_id = p.pfr_id) AS snaps
    FROM players p JOIN teams t ON t.team = p.team WHERE p.college NOT IN ('NA', '')
)

SELECT m.college AS name, 'like ' || m.full_name || ', ' || m.team AS note, COUNT(*) AS value, MAX(m.snaps) AS most,      -- the MAX picks the player
       (SELECT color FROM college_colors c WHERE c.college = m.college) AS color
FROM men m WHERE m.snaps > 0 GROUP BY m.college ORDER BY value DESC, most DESC LIMIT 10;
