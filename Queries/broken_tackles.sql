-- Goal: who is the hardest to bring down?
-- Result: the ten backs, receivers and tight ends who broke the most tackles this season

WITH broken AS (
    SELECT pfr_player_id, rushing_broken_tackles AS tackles FROM pfr_rushing
    UNION ALL
    SELECT pfr_player_id, receiving_broken_tackles FROM pfr_receiving
)

SELECT p.team, substr(p.full_name, 1, 1) || '.' || p.last_name AS name, p.position AS note, SUM(b.tackles) AS value,
       (SELECT MAX(week) FROM pfr_rushing) AS last_week
FROM broken b JOIN players p ON p.pfr_id = b.pfr_player_id
WHERE p.position IN ('RB', 'WR', 'TE')
GROUP BY p.player_id ORDER BY value DESC, name LIMIT 10;
