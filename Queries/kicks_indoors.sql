-- Goal: which kickers need a roof?
-- Result: one row per kicker who plays now, with field goals made indoors and outdoors over the last few seasons
--
-- Only kickers with at least 10 tries in each

SELECT k.kicker_player_name AS player, k.posteam AS team, MAX(k.season * 100 + k.week) AS last_kick,
       AVG(CASE WHEN h.roof IN ('dome', 'closed') THEN k.field_goal_result = 'made' END) AS indoors,
       AVG(CASE WHEN h.roof IN ('outdoors', 'open') THEN k.field_goal_result = 'made' END) AS outdoors,
       (SELECT MAX(week) FROM kicks WHERE season = (SELECT MAX(season) FROM kicks)) AS last_week
FROM kicks k JOIN game_history h ON h.game_id = k.game_id
WHERE k.field_goal_result IS NOT NULL
GROUP BY k.kicker_player_id
HAVING SUM(h.roof IN ('dome', 'closed')) >= 10 AND SUM(h.roof IN ('outdoors', 'open')) >= 10
   AND MAX(k.season) = (SELECT MAX(season) FROM kicks);
