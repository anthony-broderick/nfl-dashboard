-- Goal: which colleges sent the rookies who play the most?
-- Result: the ten colleges with the most rookie snaps on offense and defense

WITH rookies AS (
    -- some players list several schools, and the main one is first
    SELECT CASE WHEN instr(p.college, ';') THEN substr(p.college, 1, instr(p.college, ';') - 1) ELSE p.college END AS college,
           substr(p.full_name, 1, 1) || '.' || p.last_name AS player,
           SUM(s.offense_snaps + s.defense_snaps) AS snaps
    FROM snaps s JOIN players p ON p.pfr_id = s.pfr_player_id
    WHERE p.rookie = 1 AND p.college NOT IN ('NA', '')
    GROUP BY p.player_id
)

SELECT r.college AS name, COUNT(*) || CASE WHEN COUNT(*) = 1 THEN ' rookie' ELSE ' rookies' END || ', most by ' || player AS note,
       SUM(snaps) AS value, MAX(snaps) AS most,      -- SQLite takes the player from the MAX(snaps) row
       (SELECT color FROM college_colors c WHERE c.college = r.college) AS color
FROM rookies r WHERE snaps > 0
GROUP BY r.college
ORDER BY value DESC
LIMIT 10;
