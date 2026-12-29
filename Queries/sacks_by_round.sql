-- Goal: where do sacks come from in the draft?
-- Result: one row per round, with its share of this season's sacks

WITH sacks AS (
    SELECT p.draft_round, s.player_name, s.def_sacks AS sacks FROM seasons s JOIN people p ON p.player_id = s.player_id
    WHERE s.season = (SELECT MAX(season) FROM seasons) AND s.def_sacks > 0
)

SELECT COALESCE('Round ' || draft_round, 'Undrafted') AS name, 'led by ' || player_name AS note,
       SUM(sacks) / (SELECT SUM(sacks) FROM sacks) AS value, MAX(sacks) AS most      -- the MAX picks the player
FROM sacks GROUP BY draft_round ORDER BY COALESCE(draft_round, 8);
