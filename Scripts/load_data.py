import sqlite3
from pathlib import Path

import nflreadpy as nfl
import polars as pl

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
SEASON = 2026
FIRST_GAMES_SEASON = 2015      # older games show how betting lines turn into points allowed
FIRST_PLAYER_SEASON = SEASON - 3      # one season is too little to judge a kicker or quarterback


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
    "qb_epa": "REAL", "rusher_player_id": "TEXT", "pass_touchdown": "INTEGER", "rush_touchdown": "INTEGER",
    "ydstogo": "INTEGER", "pass_location": "TEXT", "air_yards": "INTEGER", "passing_yards": "INTEGER",
    "cpoe": "REAL", "epa": "REAL",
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
    "home_qb_id": "TEXT", "away_qb_id": "TEXT", "home_qb_name": "TEXT", "away_qb_name": "TEXT",
}
QB_PLAYS = {
    "game_id": "TEXT", "play_id": "INTEGER", "season": "INTEGER", "week": "INTEGER", "passer_id": "TEXT",
    "passing_yards": "INTEGER", "pass_touchdown": "INTEGER", "interception": "INTEGER", "n_blitzers": "INTEGER",
}
QB_GAMES = {
    "game_id": "TEXT", "player_id": "TEXT", "season": "INTEGER", "week": "INTEGER", "player_name": "TEXT",
    "team": "TEXT", "opponent_team": "TEXT", "attempts": "INTEGER", "passing_yards": "INTEGER",
    "passing_tds": "INTEGER", "passing_interceptions": "INTEGER", "carries": "INTEGER",
    "rushing_yards": "INTEGER", "rushing_tds": "INTEGER",
    "passing_2pt_conversions": "INTEGER", "rushing_2pt_conversions": "INTEGER",
    "rushing_fumbles_lost": "INTEGER", "sack_fumbles_lost": "INTEGER",
}

SNAPS = {
    "game_id": "TEXT", "pfr_player_id": "TEXT", "week": "INTEGER", "team": "TEXT",
    "offense_snaps": "REAL", "offense_pct": "REAL", "defense_snaps": "REAL", "defense_pct": "REAL",
    "st_snaps": "REAL",
}
PLAYERS = {
    "player_id": "TEXT", "pfr_id": "TEXT", "full_name": "TEXT", "last_name": "TEXT", "team": "TEXT",
    "position": "TEXT", "status": "TEXT", "rookie": "INTEGER", "draft_pick": "INTEGER", "draft_round": "INTEGER",
}
PLAYER_GAMES = {
    "player_id": "TEXT", "week": "INTEGER", "passing_yards": "INTEGER", "rushing_yards": "INTEGER",
    "receiving_yards": "INTEGER", "def_tackles_solo": "INTEGER", "def_tackles_with_assist": "INTEGER",
    "def_tackle_assists": "INTEGER", "def_qb_hits": "INTEGER", "def_pass_defended": "INTEGER",
}


# =======================================
# Downloading the data with only the columns we need
# =======================================
plays = nfl.load_pbp([SEASON]).select(PLAYS.keys()).with_columns(pl.col("play_id").cast(pl.Int64))
player_seasons = list(range(FIRST_PLAYER_SEASON, SEASON + 1))
old_plays = (
    nfl.load_pbp(player_seasons)
    .filter(pl.col("season_type") == "REG")
    .with_columns(pl.col("play_id").cast(pl.Int64))
)
kicks = (
    old_plays
    .filter(pl.col("play_type").is_in(["field_goal", "extra_point"]), pl.col("kicker_player_id").is_not_null())
    .select(KICKS.keys())
)
# One season at a time, because the seasons store an unused date column differently
old_ftn = pl.concat([
    nfl.load_ftn_charting([season])
    .rename({"nflverse_game_id": "game_id", "nflverse_play_id": "play_id"})
    .select("season", *FTN.keys())
    .cast({"season": pl.Int64, "play_id": pl.Int64, "n_blitzers": pl.Int64})
    for season in player_seasons
])
ftn = old_ftn.filter(pl.col("season") == SEASON).select(FTN.keys())
qb_plays = (
    old_plays
    .filter(pl.col("qb_dropback") == 1, pl.col("passer_id").is_not_null())
    .join(old_ftn.drop("season"), on=["game_id", "play_id"], how="left")
    .select(QB_PLAYS.keys())
)
qb_games = (
    nfl.load_player_stats(player_seasons)
    .filter(pl.col("season_type") == "REG", pl.col("position") == "QB",
            pl.col("attempts") + pl.col("carries") > 0)
    .select(QB_GAMES.keys())
)
ngs = (
    nfl.load_nextgen_stats([SEASON], stat_type="passing")
    .filter(pl.col("week") == 0, pl.col("season_type") == "REG")      # week 0 is the season total
    .rename({"player_gsis_id": "passer_id"})
    .select(NGS.keys())
)
snaps = nfl.load_snap_counts([SEASON]).filter(pl.col("game_type") == "REG").select(SNAPS.keys())
rounds = nfl.load_draft_picks([SEASON]).select(pl.col("pick").alias("draft_pick"), pl.col("round").alias("draft_round"))
players = (
    nfl.load_rosters([SEASON])
    .rename({"gsis_id": "player_id", "draft_number": "draft_pick"})
    .filter(pl.col("player_id").is_not_null())
    .with_columns((pl.col("rookie_year") == SEASON).fill_null(False).cast(pl.Int64).alias("rookie"))
    .with_columns(pl.when(pl.col("rookie") == 1).then("draft_pick"))      # older picks belong to older drafts
    .join(rounds, on="draft_pick", how="left")
    .select(PLAYERS.keys())
)
player_games = (
    nfl.load_player_stats([SEASON])
    .filter(pl.col("season_type") == "REG", pl.col("player_id").is_not_null())
    .select(PLAYER_GAMES.keys())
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
fill_table("qb_plays", QB_PLAYS, "game_id, play_id", qb_plays)
fill_table("qb_games", QB_GAMES, "game_id, player_id", qb_games)
fill_table("ftn_charting", FTN, "game_id, play_id", ftn)
fill_table("ngs_passing", NGS, "passer_id", ngs)
fill_table("snaps", SNAPS, "game_id, pfr_player_id", snaps)
fill_table("players", PLAYERS, "player_id", players)
fill_table("player_games", PLAYER_GAMES, "player_id, week", player_games)
fill_table("games", GAMES, "game_id", games)

con.commit()
con.close()
