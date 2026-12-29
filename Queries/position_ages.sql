-- Goal: which positions stay young?
-- Result: one row per position, with the average age of the players on the field this season (more snaps count more)

WITH aged AS (
    SELECT CASE p.depth_position WHEN 'FS' THEN 'S' WHEN 'SS' THEN 'S' WHEN 'S' THEN 'S' WHEN 'CB' THEN 'CB'
                ELSE p.position END AS position,
           s.offense_snaps + s.defense_snaps AS snaps,
           (julianday((SELECT MAX(season) FROM games) || '-09-01') - julianday(p.birth_date)) / 365.25 AS age
    FROM snaps s JOIN players p ON p.pfr_id = s.pfr_player_id
    WHERE p.birth_date IS NOT NULL
)

SELECT CASE position WHEN 'QB' THEN 'Quarterbacks' WHEN 'RB' THEN 'Running backs' WHEN 'WR' THEN 'Receivers' WHEN 'TE' THEN 'Tight ends'
            WHEN 'OL' THEN 'Offensive line' WHEN 'DL' THEN 'Defensive line' WHEN 'LB' THEN 'Linebackers'
            WHEN 'CB' THEN 'Cornerbacks' WHEN 'S' THEN 'Safeties' END AS name,
       printf('%.0f%% are 30 or older', SUM(snaps * (age >= 30)) * 100.0 / SUM(snaps)) AS note, SUM(age * snaps) / SUM(snaps) AS value
FROM aged WHERE position IN ('QB', 'RB', 'WR', 'TE', 'OL', 'DL', 'LB', 'CB', 'S')
GROUP BY position ORDER BY value DESC;
