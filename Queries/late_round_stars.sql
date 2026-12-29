-- Goal: who are the best late picks of the last ten years?
-- Result: the ten players from rounds 5 to 7 with the most career value (Pro Football Reference's number)

SELECT team, name, position || ', pick ' || pick || ' in ' || season AS note, w_av AS value
FROM draft WHERE round >= 5 AND season > (SELECT MAX(season) FROM draft) - 10 AND w_av IS NOT NULL
ORDER BY w_av DESC, pick DESC LIMIT 10;
