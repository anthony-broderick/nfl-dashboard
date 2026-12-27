-- Goal: how often each team blitzes, and how often those blitzes result in a sack
-- Result: one row per defense

-- Step 1: build a temporary table with one row per dropback
WITH dropbacks AS (
    SELECT
        p.week,             
		p.defteam,		-- needed to identify blitzing team
		p.sack,				-- 1 or 0

        -- 1 if the defense sent at least one blitzer, otherwise 0
        CASE WHEN f.n_blitzers > 0 THEN 1 ELSE 0 END AS blitzed

    FROM plays p
    -- Match each play to its FTN row. It takes both columns to identify a play.
    -- JOIN also drops plays that FTN hasn't charted yet
    JOIN ftn_charting f
      ON f.game_id = p.game_id
     AND f.play_id = p.play_id
    WHERE p.qb_dropback = 1             -- passes, sacks and scrambles only
      AND p.season_type = 'REG'         -- regular season only
)

-- Step 2: squash those rows down to one row per team
SELECT
    defteam AS team,            
    MAX(week) AS last_week,
    COUNT(*) AS dropbacks,
	SUM(blitzed) AS blitzes,

	-- out of all dropbacks
    ROUND(AVG(blitzed), 4) AS blitz_rate,
	-- out of blitzes, the case makes other plays null, and avg skips them
    ROUND(AVG(CASE WHEN blitzed = 1 THEN sack END), 4) AS sack_rate_blitzed
FROM dropbacks
GROUP BY defteam              -- group by the team on defense
ORDER BY blitz_rate DESC;