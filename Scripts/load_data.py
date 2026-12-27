import sqlite3
from pathlib import Path

import nflreadpy as nfl
import polars as pl

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
SEASON = 2026
FIRST_GAMES_SEASON = 2015      # older games show how betting lines turn into points allowed
FIRST_KICKS_SEASON = SEASON - 3      # one season is too few kicks to judge a kicker


# =======================================
# Columns list (SQL column name: type)
# =======================================
PLAYS = {
    "game_id": "TEXT", "play_id": "INTEGER", "season": "INTEGER", "season_type": "TEXT",
    "week": "INTEGER", "posteam": "TEXT", "defteam": "TEXT", "play_type": "TEXT",
    "passer_id": "TEXT", "passer": "TEXT", "qb_dropback": "INTEGER", "sack": "INTEGER",
    "qb_hit": "INTEGER", "interception": "INTEGER", "fumble_lost": "INTEGER",
    "fumbled_1_team": "TEXT", "fumble_recovery_1_team": "TEXT",
    "touchdown": "INTEGER", "td_team": "TEXT", "safety": "INTEGER",
    "punt_blocked": "INTEGER", "field_goal_result": "TEXT", "extra_point_result": "TEXT",
    "defensive_two_point_conv": "INTEGER",
    "down": "INTEGER", "yardline_100": "INTEGER", "fixed_drive": "INTEGER", "kick_distance": "INTEGER",
    "qb_epa": "REAL",
}
KICKS = {
    "game_id": "TEXT", "play_id": "INTEGER", "season": "INTEGER", "week": "INTEGER",
    "posteam": "TEXT", "kicker_player_id": "TEXT", "kicker_player_name": "TEXT",
    "kick_distance": "INTEGER", "field_goal_result": "TEXT", "extra_point_result": "TEXT",
}
FTN = {"game_id": "TEXT", "play_id": "INTEGER", "n_blitzers": "INTEGER"}
NGS = {"passer_id": "TEXT", "aggressiveness": "REAL"}
GAMES = {
    "game_id": "TEXT", "season": "INTEGER", "game_type": "TEXT", "week": "INTEGER",
    "gameday": "TEXT", "home_team": "TEXT", "away_team": "TEXT",
    "home_score": "INTEGER", "away_score": "INTEGER",
    "spread_line": "REAL", "total_line": "REAL",
}


# =======================================
# Downloading the data with only the columns we need
# =======================================
plays = nfl.load_pbp([SEASON]).select(PLAYS.keys()).with_columns(pl.col("play_id").cast(pl.Int64))
kicks = (
    nfl.load_pbp(list(range(FIRST_KICKS_SEASON, SEASON + 1)))
    .filter(pl.col("play_type").is_in(["field_goal", "extra_point"]), pl.col("season_type") == "REG",
            pl.col("kicker_player_id").is_not_null())
    .select(KICKS.keys())
    .with_columns(pl.col("play_id").cast(pl.Int64))
)
ftn = (
    nfl.load_ftn_charting([SEASON])
    .rename({"nflverse_game_id": "game_id", "nflverse_play_id": "play_id"})
    .select(FTN.keys())
)
ngs = (
    nfl.load_nextgen_stats([SEASON], stat_type="passing")
    .filter(pl.col("week") == 0, pl.col("season_type") == "REG")      # week 0 is the season total
    .rename({"player_gsis_id": "passer_id"})
    .select(NGS.keys())
)
games = nfl.load_schedules(list(range(FIRST_GAMES_SEASON, SEASON + 1))).select(GAMES.keys())


# =======================================
# Rebuild each table and fill it
# =======================================
con = sqlite3.connect(FOLDER / "nfl.db")


def fill_table(name, columns, key, data):
    # Everything is downloaded again each run, so it's safe to start the table over
    column_list = ", ".join(f"{col} {kind}" for col, kind in columns.items())
    con.execute(f"DROP TABLE IF EXISTS {name}")
    con.execute(f"CREATE TABLE {name} ({column_list}, PRIMARY KEY ({key}))")
    marks = ",".join("?" * len(columns))
    con.executemany(f"INSERT INTO {name} VALUES ({marks})", data.rows())
    print(name, con.execute(f"SELECT COUNT(*) FROM {name}").fetchone()[0])


fill_table("plays", PLAYS, "game_id, play_id", plays)
fill_table("kicks", KICKS, "game_id, play_id", kicks)
fill_table("ftn_charting", FTN, "game_id, play_id", ftn)
fill_table("ngs_passing", NGS, "passer_id", ngs)
fill_table("games", GAMES, "game_id", games)

con.commit()
con.close()
