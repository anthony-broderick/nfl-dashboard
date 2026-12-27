-- Goal: how often each QB gets hit or sacked, when blitzed vs. not blitzed
-- Result: one row per QB

-- Step 1: build a temporary table with one row per dropback
WITH dropbacks AS (
    SELECT
        p.passer_id,
        p.passer,
        p.posteam,          -- the team on offense, so the QB's team
        p.week,             -- needed later to find his latest team

        -- 1 if the defense sent at least one blitzer, otherwise 0
        CASE WHEN f.n_blitzers > 0 THEN 1 ELSE 0 END AS blitzed,

        -- 1 if he was sacked or hit. OR counts a play once even if both happened
        CASE WHEN p.sack = 1 OR p.qb_hit = 1 THEN 1 ELSE 0 END AS got_hit
    FROM plays p
    -- Match each play to its FTN row. It takes both columns to identify a play.
    -- JOIN also drops plays that FTN hasn't charted yet
    JOIN ftn_charting f
      ON f.game_id = p.game_id
     AND f.play_id = p.play_id
    WHERE p.qb_dropback = 1             -- passes, sacks and scrambles only
      AND p.season_type = 'REG'         -- regular season only
      AND p.passer_id IS NOT NULL       -- skip plays with no QB listed
)

-- Step 2: squash those rows down to one row per QB
SELECT
    passer_id,
    passer AS qb,
    posteam AS team,            -- SQLite takes this from the MAX(week) row
    MAX(week) AS last_week,     -- his most recent week, so team is his latest
    COUNT(*) AS dropbacks,

    -- The average of 0s and 1s is a rate. With no ELSE, the other plays
    -- become NULL, and AVG ignores NULLs
    ROUND(AVG(CASE WHEN blitzed = 1 THEN got_hit END), 4) AS hit_rate_blitzed,
    ROUND(AVG(CASE WHEN blitzed = 0 THEN got_hit END), 4) AS hit_rate_not_blitzed
FROM dropbacks
GROUP BY passer_id              -- by ID, because two QBs are named J.Daniels
HAVING COUNT(*) >= 100          -- drop small samples. HAVING filters after grouping
ORDER BY hit_rate_blitzed DESC;