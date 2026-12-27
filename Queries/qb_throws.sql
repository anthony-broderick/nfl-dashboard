-- Goal: where on the field does each quarterback throw?
-- Result: one row per QB, depth and side, for the 32 QBs with the most passes

WITH throws AS (
    SELECT passer_id, passer, posteam, week, pass_location AS side,
           CASE WHEN air_yards >= 20 THEN 0
                WHEN air_yards >= 10 THEN 1
                WHEN air_yards >= 0 THEN 2
                ELSE 3 END AS depth      -- 0 = 20+ yards downfield ... 3 = behind the line
    FROM plays
    WHERE season_type = 'REG'
      AND passer_id IS NOT NULL
      AND pass_location IS NOT NULL      -- leaves out sacks and most passes thrown away
      AND air_yards IS NOT NULL
      AND down IS NOT NULL               -- leaves out two-point tries
),
qbs AS (
    SELECT passer_id, passer AS qb, posteam AS team,      -- SQLite takes these from the MAX(week) row
           MAX(week) AS last_week, COUNT(*) AS passes
    FROM throws
    GROUP BY passer_id
    ORDER BY passes DESC, passer_id
    LIMIT 32
)

SELECT q.passer_id, q.qb, q.team, q.last_week, q.passes, t.depth, t.side,
       ROUND(COUNT(*) * 1.0 / q.passes, 4) AS share
FROM qbs q
JOIN throws t ON t.passer_id = q.passer_id
GROUP BY q.passer_id, t.depth, t.side
ORDER BY SUBSTR(q.qb, INSTR(q.qb, '.') + 1), q.passer_id, t.depth, t.side;
