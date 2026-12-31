import sqlite3
from datetime import date, timedelta
from pathlib import Path

import nflreadpy as nfl
import polars as pl

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
# The newest season with a finished game, so nothing needs changing each year
SEASON = nfl.load_schedules().filter(pl.col("home_score").is_not_null())["season"].max()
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
    "home_team": "TEXT", "away_team": "TEXT", "qtr": "INTEGER", "game_seconds_remaining": "INTEGER",
    "home_wp": "REAL", "total_home_score": "INTEGER", "total_away_score": "INTEGER",
    "penalty": "INTEGER", "penalty_type": "TEXT", "yards_gained": "INTEGER", "receiver_player_id": "TEXT", "td_player_id": "TEXT",
    "run_location": "TEXT", "run_gap": "TEXT", "third_down_converted": "INTEGER", "fixed_drive_result": "TEXT",
}
KICKS = {
    "game_id": "TEXT", "play_id": "INTEGER", "season": "INTEGER", "week": "INTEGER",
    "posteam": "TEXT", "kicker_player_id": "TEXT", "kicker_player_name": "TEXT",
    "kick_distance": "INTEGER", "field_goal_result": "TEXT", "extra_point_result": "TEXT",
}
FTN = {"game_id": "TEXT", "play_id": "INTEGER", "n_blitzers": "INTEGER"}
GAMES = {
    "game_id": "TEXT", "season": "INTEGER", "game_type": "TEXT", "week": "INTEGER",
    "gameday": "TEXT", "home_team": "TEXT", "away_team": "TEXT",
    "home_score": "INTEGER", "away_score": "INTEGER",
    "spread_line": "REAL", "total_line": "REAL",
    "home_qb_id": "TEXT", "away_qb_id": "TEXT", "home_qb_name": "TEXT", "away_qb_name": "TEXT",
}
# Every game since 1999, for facts about the league. The predictions only use the games table
GAME_HISTORY = {
    "game_id": "TEXT", "season": "INTEGER", "game_type": "TEXT", "week": "INTEGER", "gameday": "TEXT",
    "gametime": "TEXT", "home_team": "TEXT", "away_team": "TEXT", "home_score": "INTEGER", "away_score": "INTEGER",
    "location": "TEXT", "roof": "TEXT", "temp": "INTEGER",
    "stadium": "TEXT", "home_rest": "INTEGER", "away_rest": "INTEGER", "spread_line": "REAL",
    "home_coach": "TEXT", "away_coach": "TEXT",
}
DIVISIONS = {"team": "TEXT", "division": "TEXT", "nick": "TEXT"}
# The coming season's games. Empty until the league announces them in May
NEXT_GAMES = {
    "game_id": "TEXT", "season": "INTEGER", "week": "INTEGER", "home_team": "TEXT", "away_team": "TEXT",
    "home_rest": "INTEGER", "away_rest": "INTEGER", "roof": "TEXT",
}
# Every player's season totals since 2010, to compare seasons, rookies and draft rounds
SEASONS = {
    "player_id": "TEXT", "season": "INTEGER", "player_name": "TEXT", "position": "TEXT", "team": "TEXT", "games": "INTEGER",
    "passing_yards": "INTEGER", "rushing_yards": "INTEGER", "receiving_yards": "INTEGER", "points": "REAL",
    "tackles": "INTEGER", "def_sacks": "REAL", "def_interceptions": "INTEGER", "fg_made": "INTEGER", "fg_att": "INTEGER",
    "carries": "INTEGER", "targets": "INTEGER", "epa": "REAL",
}
# Everyone who ever played, with where he came from
PEOPLE = {
    "player_id": "TEXT", "pfr_id": "TEXT", "name": "TEXT", "position": "TEXT", "birth_date": "TEXT",
    "rookie_season": "INTEGER", "last_season": "INTEGER", "draft_round": "INTEGER",
    "latest_team": "TEXT", "status": "TEXT",
}
COMBINE = {
    "season": "INTEGER", "pfr_id": "TEXT", "name": "TEXT", "position": "TEXT", "college": "TEXT",
    "weight": "INTEGER", "forty": "REAL", "broad_jump": "INTEGER",
}
DRAFT = {
    "season": "INTEGER", "pick": "INTEGER", "round": "INTEGER", "team": "TEXT", "player_id": "TEXT", "name": "TEXT",
    "position": "TEXT", "category": "TEXT", "side": "TEXT", "college": "TEXT", "probowls": "INTEGER",
    "seasons_started": "INTEGER", "w_av": "INTEGER",
}
COLLEGE_COLORS = {"college": "TEXT", "color": "TEXT"}
# Schools the two sources spell differently
COLLEGE_NAMES = {
    "Ole Miss": "Mississippi", "NC State": "N.C. State", "Southern Miss": "Southern Mississippi", "UConn": "Connecticut",
    "UTSA": "Texas-San Antonio", "UT San Antonio": "Texas-San Antonio", "Louisiana": "Louisiana-Lafayette",
    "App State": "Appalachian State", "UTEP": "Texas-El Paso", "San José State": "San Jose State",
    "Middle Tennessee": "Middle Tennessee State", "Miami (OH)": "Miami (Ohio)", "Chattanooga": "Tennessee-Chattanooga",
    "Hawai'i": "Hawaii", "Sam Houston": "Sam Houston State", "Stephen F. Austin": "Stephen F. Austin State",
}
# The draft and combine lists shorten some schools
PFR_COLLEGES = {
    "Miami (FL)": "Miami", "Miami (OH)": "Miami (Ohio)", "Boston Col.": "Boston College", "Central Florida": "UCF",
    "Ala-Birmingham": "UAB", "Alabama-Birmingham": "UAB", "Louisiana": "Louisiana-Lafayette", "Southern Miss": "Southern Mississippi",
    "North Carolina State": "N.C. State", "Chattanooga": "Tennessee-Chattanooga", "Tenn-Chattanooga": "Tennessee-Chattanooga",
    "La-Monroe": "UL Monroe", "Louisiana State": "LSU", "Middle Tenn. State": "Middle Tennessee State",
    "S.F. Austin": "Stephen F. Austin State", "Stephen F. Austin": "Stephen F. Austin State",
}
# Pro Football Reference's team names that differ from ours, old cities included
PFR_TEAMS = {
    "GNB": "GB", "KAN": "KC", "LAR": "LA", "RAM": "LA", "STL": "LA", "LVR": "LV", "OAK": "LV", "RAI": "LV", "NOR": "NO",
    "NWE": "NE", "SDG": "LAC", "SFO": "SF", "TAM": "TB", "PHO": "ARI",
}
REFEREES = {"game_id": "TEXT", "official_name": "TEXT"}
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
# Every game of a running back, receiver or tight end with a carry or a target
SKILL_GAMES = {
    "game_id": "TEXT", "player_id": "TEXT", "season": "INTEGER", "week": "INTEGER", "player_name": "TEXT",
    "position": "TEXT", "team": "TEXT", "opponent_team": "TEXT",
    "carries": "INTEGER", "rushing_yards": "INTEGER", "rushing_tds": "INTEGER",
    "targets": "INTEGER", "receptions": "INTEGER", "receiving_yards": "INTEGER", "receiving_tds": "INTEGER",
    "receiving_yards_after_catch": "INTEGER",
    "rushing_2pt_conversions": "INTEGER", "receiving_2pt_conversions": "INTEGER",
    "rushing_fumbles_lost": "INTEGER", "receiving_fumbles_lost": "INTEGER",
}

SNAPS = {
    "game_id": "TEXT", "pfr_player_id": "TEXT", "week": "INTEGER", "team": "TEXT",
    "offense_snaps": "REAL", "offense_pct": "REAL", "defense_snaps": "REAL", "defense_pct": "REAL",
    "st_snaps": "REAL",
}
PLAYERS = {
    "player_id": "TEXT", "pfr_id": "TEXT", "full_name": "TEXT", "last_name": "TEXT", "team": "TEXT",
    "position": "TEXT", "status": "TEXT", "rookie": "INTEGER", "draft_pick": "INTEGER", "draft_round": "INTEGER",
    "depth_position": "TEXT", "jersey_number": "INTEGER", "birth_date": "TEXT", "college": "TEXT",
    "height": "INTEGER", "weight": "INTEGER",
}
PLAYER_GAMES = {
    "player_id": "TEXT", "week": "INTEGER", "passing_yards": "INTEGER", "rushing_yards": "INTEGER",
    "receiving_yards": "INTEGER", "def_tackles_solo": "INTEGER", "def_tackles_with_assist": "INTEGER",
    "def_tackle_assists": "INTEGER", "def_qb_hits": "INTEGER", "def_pass_defended": "INTEGER",
    "game_id": "TEXT", "team": "TEXT", "opponent_team": "TEXT",
    "passing_tds": "INTEGER", "passing_interceptions": "INTEGER", "passing_2pt_conversions": "INTEGER",
    "carries": "INTEGER", "rushing_tds": "INTEGER", "rushing_2pt_conversions": "INTEGER",
    "targets": "INTEGER", "receptions": "INTEGER", "receiving_tds": "INTEGER", "receiving_2pt_conversions": "INTEGER",
    "sack_fumbles_lost": "INTEGER", "rushing_fumbles_lost": "INTEGER", "receiving_fumbles_lost": "INTEGER",
    "special_teams_tds": "INTEGER", "def_tds": "INTEGER", "def_sacks": "REAL", "def_interceptions": "INTEGER",
    "def_tackles_for_loss": "INTEGER",
    "receiving_air_yards": "INTEGER", "receiving_first_downs": "INTEGER", "rushing_first_downs": "INTEGER",
}
PFR_RUSHING = {
    "game_id": "TEXT", "pfr_player_id": "TEXT", "week": "INTEGER", "carries": "INTEGER",
    "rushing_yards_before_contact": "INTEGER", "rushing_yards_after_contact": "INTEGER",
    "rushing_broken_tackles": "INTEGER",
}
PFR_RECEIVING = {
    "game_id": "TEXT", "pfr_player_id": "TEXT", "week": "INTEGER", "receiving_drop": "INTEGER",
    "receiving_broken_tackles": "INTEGER",
}
PFR_DEFENSE = {
    "game_id": "TEXT", "pfr_player_id": "TEXT", "week": "INTEGER", "def_targets": "INTEGER",
    "def_yards_allowed": "INTEGER", "def_receiving_td_allowed": "INTEGER", "def_pressures": "INTEGER",
    "def_tackles_combined": "INTEGER", "def_missed_tackles": "INTEGER",
}


# =======================================
# Downloading the data with only the columns we need
# =======================================
plays = nfl.load_pbp([SEASON]).select(PLAYS.keys()).with_columns(pl.col("play_id").cast(pl.Int64))
games = nfl.load_schedules(list(range(FIRST_GAMES_SEASON, SEASON + 1))).select(GAMES.keys())
stats = nfl.load_player_stats([SEASON])      # every player's games this season

# Only fully finished weeks count, so no chart mixes in a new week's first game.
# A game is finished once its plays and player stats are here too, because its score arrives hours earlier
this_season = games.filter(pl.col("season") == SEASON)
finished = (pl.col("home_score").is_not_null() & pl.col("game_id").is_in(plays["game_id"].unique().to_list())
            & pl.col("game_id").is_in(stats["game_id"].unique().to_list()))
old = pl.col("gameday") < str(date.today() - timedelta(days=7))
canceled = this_season.filter(old, pl.col("home_score").is_null())["game_id"].to_list()      # these must not hold a week back forever
open_weeks = this_season.filter(~finished, ~old)["week"].unique().to_list()
open_games = this_season.filter(pl.col("week").is_in(open_weeks))["game_id"].to_list()


def hide_open_weeks(schedule):
    """The schedule without canceled games, and without scores in weeks that aren't finished."""
    is_open = pl.col("game_id").is_in(open_games)
    return schedule.filter(~pl.col("game_id").is_in(canceled)).with_columns(pl.when(~is_open).then(pl.col("home_score", "away_score")))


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
skill_games = (
    nfl.load_player_stats(player_seasons)
    .filter(pl.col("season_type") == "REG", pl.col("position").is_in(["RB", "FB", "WR", "TE"]),
            pl.col("carries") + pl.col("targets") > 0)
    .select(SKILL_GAMES.keys())
)
snaps = nfl.load_snap_counts([SEASON]).filter(pl.col("game_type") == "REG").select(SNAPS.keys())
rounds = nfl.load_draft_picks([SEASON]).select(pl.col("pick").alias("draft_pick"), pl.col("round").alias("draft_round"))
players = (
    nfl.load_rosters([SEASON])
    .rename({"gsis_id": "player_id", "draft_number": "draft_pick",
             "depth_chart_position": "depth_position"})
    .filter(pl.col("player_id").is_not_null())
    .with_columns((pl.col("rookie_year") == SEASON).fill_null(False).cast(pl.Int64).alias("rookie"))
    .with_columns(pl.col("birth_date").cast(pl.String))
    .with_columns(pl.when(pl.col("rookie") == 1).then("draft_pick"))      # older picks belong to older drafts
    .join(rounds, on="draft_pick", how="left")
    .select(PLAYERS.keys())
)
player_games = (
    stats
    .filter(pl.col("season_type") == "REG", pl.col("player_id").is_not_null())
    .select(PLAYER_GAMES.keys())
)
pfr_rushing, pfr_receiving, pfr_defense = [
    nfl.load_pfr_advstats([SEASON], stat_type=kind, summary_level="week")
    .filter(pl.col("game_type") == "REG").select(columns.keys())
    for kind, columns in [("rush", PFR_RUSHING), ("rec", PFR_RECEIVING), ("def", PFR_DEFENSE)]
]
referees = (
    nfl.load_officials().filter(pl.col("season") == SEASON, pl.col("position") == "Referee")
    .select(REFEREES.keys()).unique("game_id")
)
# This season's totals are added up from its finished weeks. The older ones come ready-made
old_seasons = nfl.load_player_stats(list(range(2010, SEASON)), summary_level="reg").rename({"recent_team": "team"})
names = ["player_name", "position", "team"]
totals = [name for name, kind in stats.schema.items() if kind.is_numeric() and name in old_seasons.columns and name != "season"]
this_year = (
    stats.filter(pl.col("season_type") == "REG", ~pl.col("game_id").is_in(open_games)).sort("week")
    .group_by("player_id", "season").agg(pl.col(names).last(), pl.col(totals).sum(), pl.len().alias("games"))
)
seasons = (
    pl.concat([old_seasons, this_year], how="diagonal_relaxed")
    .filter(pl.col("player_id").is_not_null())
    # nflverse takes 2 points for an interception, and our league takes 1. It leaves out kickers' points
    .with_columns((pl.col("fantasy_points_ppr").fill_null(0) + pl.col("passing_interceptions").fill_null(0)
                   + 3 * pl.sum_horizontal("fg_made_0_19", "fg_made_20_29", "fg_made_30_39") + 4 * pl.col("fg_made_40_49").fill_null(0)
                   + 5 * pl.sum_horizontal("fg_made_50_59", "fg_made_60_") + pl.col("pat_made").fill_null(0)).alias("points"),
                  pl.sum_horizontal("passing_epa", "rushing_epa").alias("epa"),
                  (pl.col("def_tackles_solo") + pl.col("def_tackles_with_assist") + pl.col("def_tackle_assists")).alias("tackles"))
    .select(SEASONS.keys()).unique(["player_id", "season"])
)
people = (
    nfl.load_players().rename({"gsis_id": "player_id", "display_name": "name"})
    .filter(pl.col("player_id").is_not_null()).with_columns(pl.col("birth_date").cast(pl.String))
    .select(PEOPLE.keys()).unique("player_id")
)



def full_college(name):
    """Miami (FL) becomes Miami and Ohio St. becomes Ohio State, as in the player list."""
    return (pl.col(name).str.replace(r" St\.?$", " State").str.replace(r"^West\. ", "Western ").str.replace(r"^East\. ", "Eastern ")
            .replace(PFR_COLLEGES))


def load_college_colors():
    """Each college's main color. The charts use chalk for a college that isn't here, so a missing file is no problem."""
    for season in [SEASON, SEASON - 1]:
        try:
            colors = pl.read_parquet("https://raw.githubusercontent.com/sportsdataverse/cfbfastR-data/main/team_info/parquet/"
                                     f"cfb_team_info_{season}.parquet")
            return (
                colors.with_columns(pl.col("school").replace(COLLEGE_NAMES).alias("college"))
                .filter(pl.col("color").str.contains("^#[0-9a-fA-F]{6}$")).select(COLLEGE_COLORS.keys()).unique("college")
            )
        except Exception as error:
            print(f"No college colors for {season}: {error}")
    return pl.DataFrame(schema={"college": pl.String, "color": pl.String})


combine = (
    nfl.load_combine().rename({"player_name": "name", "pos": "position", "school": "college", "wt": "weight"})
    .with_columns(full_college("college")).select(COMBINE.keys())
)
draft = (
    nfl.load_draft_picks().rename({"gsis_id": "player_id", "pfr_player_name": "name"})
    .with_columns(pl.col("team").replace(PFR_TEAMS), full_college("college")).select(DRAFT.keys())
)
college_colors = load_college_colors()
divisions = nfl.load_teams().rename({"team_abbr": "team", "team_division": "division", "team_nick": "nick"}).select(DIVISIONS.keys())
next_games = nfl.load_schedules().filter(pl.col("season") == SEASON + 1, pl.col("game_type") == "REG").select(NEXT_GAMES.keys())
game_history = nfl.load_schedules().filter(pl.col("season") <= SEASON).select(GAME_HISTORY.keys()).pipe(hide_open_weeks)
games = hide_open_weeks(games)


# =======================================
# Rebuild each table and fill it
# =======================================
con = sqlite3.connect(FOLDER / "nfl.db")


def fill_table(name, columns, key, data):
    if "game_id" in columns and "home_score" not in columns:
        data = data.filter(~pl.col("game_id").is_in(open_games))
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
fill_table("skill_games", SKILL_GAMES, "game_id, player_id", skill_games)
fill_table("ftn_charting", FTN, "game_id, play_id", ftn)
fill_table("snaps", SNAPS, "game_id, pfr_player_id", snaps)
fill_table("players", PLAYERS, "player_id", players)
fill_table("player_games", PLAYER_GAMES, "player_id, week", player_games)
fill_table("pfr_rushing", PFR_RUSHING, "game_id, pfr_player_id", pfr_rushing)
fill_table("pfr_receiving", PFR_RECEIVING, "game_id, pfr_player_id", pfr_receiving)
fill_table("pfr_defense", PFR_DEFENSE, "game_id, pfr_player_id", pfr_defense)
fill_table("games", GAMES, "game_id", games)
fill_table("referees", REFEREES, "game_id", referees)
fill_table("seasons", SEASONS, "player_id, season", seasons)
fill_table("people", PEOPLE, "player_id", people)
fill_table("combine", COMBINE, "season, name, position, college", combine.unique(["season", "name", "position", "college"]))
fill_table("draft", DRAFT, "season, pick", draft)
fill_table("college_colors", COLLEGE_COLORS, "college", college_colors)
fill_table("divisions", DIVISIONS, "team", divisions)
fill_table("next_games", NEXT_GAMES, "game_id", next_games)
fill_table("game_history", GAME_HISTORY, "game_id", game_history)

con.commit()
con.close()
