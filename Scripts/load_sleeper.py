"""Downloads Sleeper's weekly DEF, K and QB predictions into nfl.db, to compare with ours.

This feed is free but Sleeper doesn't document it, so it could change or stop.
If it does, only the comparison image goes missing; nothing else uses this table.
"""
import json
import sqlite3
import subprocess
from pathlib import Path

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
URL = "https://api.sleeper.com/projections/nfl/{season}/{week}?season_type=regular&position[]=DEF&position[]=K&position[]=QB"
TEAMS = {"LAR": "LA"}      # Sleeper's code: ours

# Expected stats to keep (Sleeper's names). A stat that's missing means zero
STATS = ["sack", "int", "fum_rec", "def_td", "st_td", "safe", "blk_kick", "pts_allow",
         "fgm_0_19", "fgm_20_29", "fgm_30_39", "fgm_40_49", "fgm_50p", "xpm",
         "pass_yd", "pass_td", "pass_int", "rush_yd", "rush_td", "pass_2pt", "rush_2pt", "fum_lost"]

con = sqlite3.connect(FOLDER / "nfl.db")
weeks = con.execute("""
    SELECT DISTINCT season, week FROM games
    WHERE game_type = 'REG' AND home_score IS NOT NULL AND season = (SELECT MAX(season) FROM games)
    ORDER BY week""").fetchall()

rows = []
for season, week in weeks:
    # curl is what Sleeper's own API guide uses. -f stops on an error, -g allows the [] in the address
    download = subprocess.run(["curl", "-fsSg", "--max-time", "30", URL.format(season=season, week=week)],
                              capture_output=True, check=True)
    players = json.loads(download.stdout)
    for item in players:
        player, stats = item["player"], item["stats"]
        if not item["team"] or not stats.get("gp"):      # not expected to play
            continue
        name = f"{player['first_name'][0]}.{player['last_name']}"      # B.Aubrey, like nflverse
        rows.append([season, week, TEAMS.get(item["team"], item["team"]), player["position"], name]
                    + [stats.get(stat, 0) for stat in STATS])
if not rows:
    raise SystemExit("Sleeper sent no predictions, so its table was not changed")

con.execute("DROP TABLE IF EXISTS sleeper_projections")
con.execute(f"CREATE TABLE sleeper_projections (season, week, team, position, name, {', '.join(f'[{s}]' for s in STATS)})")
con.executemany(f"INSERT INTO sleeper_projections VALUES ({','.join('?' * (5 + len(STATS)))})", rows)
con.commit()
con.close()
print("sleeper_projections", len(rows))
