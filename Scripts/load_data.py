import sqlite3
from pathlib import Path

import nflreadpy as nfl
import polars as pl

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
SEASON = 2026


# =======================================
# Columns list
# =======================================
play_cols = ["game_id", "play_id", "season", "season_type", "week", "posteam",
             "passer_id", "passer", "qb_dropback", "sack", "qb_hit", "defteam"]
ftn_cols = ["nflverse_game_id", "nflverse_play_id", "n_blitzers"]


# =======================================
# Downloading the data with only the columns we need
# =======================================

plays = nfl.load_pbp([SEASON]).select(play_cols).with_columns(pl.col("play_id").cast(pl.Int64))
ftn = nfl.load_ftn_charting([SEASON]).select(ftn_cols)

# =======================================
# SQL portion of creating tables
# =======================================

# Create the tables if they don't exist yet
con = sqlite3.connect(FOLDER / "nfl.db")
con.executescript("""
CREATE TABLE IF NOT EXISTS plays (
    game_id TEXT, play_id INTEGER, season INTEGER, season_type TEXT,
    week INTEGER, posteam TEXT, passer_id TEXT, passer TEXT,
    qb_dropback INTEGER, sack INTEGER, qb_hit INTEGER, defteam TEXT,
    PRIMARY KEY (game_id, play_id)
);
CREATE TABLE IF NOT EXISTS ftn_charting (
    game_id TEXT, play_id INTEGER, n_blitzers INTEGER,
    PRIMARY KEY (game_id, play_id)
);
""")

# =======================================
# Update and replace values
# =======================================

# Add new plays and update existing ones
con.executemany("INSERT OR REPLACE INTO plays VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", plays.rows())
con.executemany("INSERT OR REPLACE INTO ftn_charting VALUES (?,?,?)", ftn.rows())
con.commit()


# =======================================
# Printing count and closing connection
# =======================================

for table in ["plays", "ftn_charting"]:
    print(table, con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0])
con.close()