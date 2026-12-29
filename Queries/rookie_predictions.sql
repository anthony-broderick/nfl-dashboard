-- Goal: which new rookies will score the most fantasy points?
-- Result: the drafted rookies of the coming season, best first. Empty until the draft
--
-- Predicted points = what players at his position picked within ten spots of him averaged as rookies since 2010

WITH history AS (
    SELECT d.position, d.pick, s.points / s.games AS points
    FROM draft d JOIN seasons s ON s.player_id = d.player_id AND s.season = d.season
    WHERE s.games >= 4 AND s.position = d.position
)

SELECT d.team, d.name, d.position || ', pick ' || d.pick AS note, d.season, AVG(h.points) AS value
FROM draft d JOIN history h ON h.position = d.position AND h.pick BETWEEN d.pick - 10 AND d.pick + 10
WHERE d.season > (SELECT MAX(season) FROM seasons) AND d.position IN ('QB', 'RB', 'WR', 'TE')
GROUP BY d.season, d.pick HAVING COUNT(*) >= 3 ORDER BY value DESC, d.pick LIMIT 10;
