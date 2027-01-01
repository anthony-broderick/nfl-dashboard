"""Draws the Data Insights images from nfl.db, sized for an Instagram post (1080 x 1350)."""
import math
import sqlite3
from collections import defaultdict
from datetime import date
from pathlib import Path

import matplotlib
matplotlib.use("Agg")       # draw straight to files, no window needed
import matplotlib.pyplot as plt
import numpy as np
from matplotlib import font_manager
from matplotlib.colors import LinearSegmentedColormap
from matplotlib.offsetbox import AnnotationBbox, OffsetImage
from matplotlib.patches import Rectangle
from matplotlib.patheffects import withStroke

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
QUERIES = FOLDER / "Queries"
ASSETS = FOLDER / "Assets"
IMAGES = FOLDER / "Images"
BLUE, DARK, WHITE = "#3b7bb0", "#2b6190", "#ffffff"      # same blue as the website
YELLOW, GREEN, AMBER, RED = "#ffe27a", "#1f7a45", "#8a6500", "#b83232"
CLOSE = 2      # a prediction within this many points counts as close
BADGE_SIZES = [48, 42, 36]      # pixels. Crowded charts get smaller ones
CREDIT = "Data: nflverse"
FTN_CREDIT = "Data: nflverse and FTN Data (CC BY-SA 4.0)"
ROOKIE_CREDIT = "Data: nflverse and Pro Football Reference"
COLLEGE_CREDIT = "Data: nflverse and cfbfastR (CC BY 4.0)"

HEADING = font_manager.FontProperties(fname=ASSETS / "fonts" / "CabinSketch-Bold.ttf")
TEXT = font_manager.FontProperties(fname=ASSETS / "fonts" / "Schoolbell-Regular.ttf")
LINE = {"lw": 4, "marker": "o", "ms": 11, "mec": DARK, "mew": 2}
HEAT = LinearSegmentedColormap.from_list("heat", ["#1f4a70", "#6f8f8c", YELLOW])      # low to high
BADGES = {file.stem: plt.imread(file) for file in (ASSETS / "badges").glob("*.png")}


# =======================================
# Getting the numbers
# =======================================
def run(con, name):
    """Runs a query file and returns its rows as dictionaries."""
    return [dict(row) for row in con.execute((QUERIES / f"{name}.sql").read_text())]


def predict_past_weeks(con, kinds=("def", "k", "qb")):
    """Fills past_def_predictions, past_k_predictions and so on with what we'd have predicted each week.

    It works in a copy of the database, from the newest finished week back to the first.
    Each time it hides one more week of scores, so the prediction queries think that
    week is still coming up. nfl.db itself isn't changed.
    """
    weeks = con.execute("""
        SELECT season, week FROM games
        WHERE game_type = 'REG' AND season = (SELECT MAX(season) FROM games)
        GROUP BY season, week
        HAVING COUNT(home_score) = COUNT(*)      -- every game is finished
        ORDER BY week DESC""").fetchall()
    if not weeks:
        raise SystemExit("No finished week yet, so there is nothing to draw")

    past = sqlite3.connect(":memory:")
    con.backup(past)
    for i, (season, week) in enumerate(weeks):
        past.execute("UPDATE games SET home_score = NULL, away_score = NULL WHERE season = ? AND week >= ?",
                     (season, week))
        for position in kinds:
            cursor = past.execute((QUERIES / f"{position}_predictions.sql").read_text())
            columns = [col[0] for col in cursor.description]
            if i == 0:
                con.execute(f"CREATE TEMP TABLE past_{position}_predictions ({', '.join(columns)})")
            con.executemany(
                f"INSERT INTO past_{position}_predictions VALUES ({','.join('?' * len(columns))})", cursor)
    past.close()


def predict_playoffs(con):
    """Predicts the next playoff round. Returns the round and each position's rows, or None when there isn't one.

    The prediction queries only know the regular season. So in a copy of the database, this season's playoff games
    are marked as regular season games, and the queries see the round as the next week. nfl.db itself isn't changed.
    Playoff kicks and QB games aren't in nfl.db, so a player's own accuracy comes from the regular season.
    """
    season = "season = (SELECT MAX(season) FROM games)"
    coming = con.execute(f"SELECT game_type FROM games WHERE {season} AND home_score IS NULL ORDER BY week").fetchone()
    names = {"WC": "Wild card", "DIV": "Divisional", "CON": "Championship", "SB": "Super Bowl"}
    if not coming or coming[0] not in names:
        return None
    copy = sqlite3.connect(":memory:")
    con.commit()      # a copy would wait forever for unsaved changes. Only the temporary tables have any
    con.backup(copy)
    copy.row_factory = con.row_factory
    copy.execute(f"UPDATE games SET game_type = 'REG' WHERE {season}")
    copy.execute("UPDATE plays SET season_type = 'REG'")
    rows = {position: run(copy, f"{position}_predictions") for position in ["qb", "def", "k", "skill"]}
    copy.close()
    return names[coming[0]], rows


# =======================================
# Drawing
# =======================================
def new_image(title, subtitle, credit):
    fig = plt.figure(figsize=(10.8, 13.5), dpi=100, facecolor=BLUE)
    fig.text(0.06, 0.955, title, fontproperties=HEADING, fontsize=43, color=WHITE, va="top")
    fig.text(0.06, 0.895, subtitle, fontproperties=TEXT, fontsize=23, color=WHITE, va="top")
    fig.text(0.06, 0.02, credit, fontproperties=TEXT, fontsize=16, color=WHITE)
    return fig


def save(fig, name):
    IMAGES.mkdir(exist_ok=True)
    fig.savefig(IMAGES / f"{name}.jpg", pil_kwargs={"quality": 92})      # Instagram only takes JPEG
    plt.close(fig)
    print("drew", name)


def add_badge(ax, team, x, y, size):
    """Puts a team's chalk badge on the chart."""
    picture = OffsetImage(BADGES[team], zoom=size * 0.72 / BADGES[team].shape[0], resample=True)
    ax.add_artist(AnnotationBbox(picture, (x, y), frameon=False, zorder=3, annotation_clip=False))


def style_axes(ax, x_title, y_title):
    ax.set_xlabel(x_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.set_ylabel(y_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.tick_params(colors=WHITE, length=0, pad=8)
    for tick in ax.get_xticklabels() + ax.get_yticklabels():
        tick.set(fontproperties=TEXT, fontsize=18)
    ax.spines[:].set_visible(False)


def spread_out(ax, xs, ys, size):
    """Nudges overlapping badges apart, just far enough to read each one.

    A badge never crosses an average line, so every team stays in its own corner,
    and never moves far, so a few may still touch on a crowded chart.
    Returns the new spots and the farthest any badge moved, in pixels.
    """
    real = ax.transData.transform(list(zip(xs, ys)))
    spots = [list(spot) for spot in real]
    lines = ax.transData.transform((sum(xs) / len(xs), sum(ys) / len(ys)))
    corners = [[spot[side] >= lines[side] for side in (0, 1)] for spot in spots]
    for _ in range(500):
        moved = False
        for i, one in enumerate(spots):
            for two in spots[i + 1:]:
                gaps = [two[0] - one[0], two[1] - one[1]]
                side = 0 if abs(gaps[0]) >= abs(gaps[1]) else 1      # the way that needs the smaller push
                overlap = size - abs(gaps[side])
                if overlap > 0.5:
                    push = overlap / 2 if gaps[side] >= 0 else -overlap / 2
                    one[side] -= push
                    two[side] += push
                    moved = True
        for spot, start, corner in zip(spots, real, corners):
            for side in (0, 1):
                spot[side] = min(max(spot[side], start[side] - size), start[side] + size)
                spot[side] = max(spot[side], lines[side] + 1) if corner[side] else min(spot[side], lines[side] - 1)
        if not moved:
            break
    farthest = max(math.dist(spot, start) for spot, start in zip(spots, real))
    return ax.transData.inverted().transform(spots), farthest


def quadrant(name, rows, x, y, title, subtitle, x_title, y_title, corners, credit,
             x_format="{x:.0%}", y_format="{x:.0%}"):
    """A scatter plot of badges split into four by the average lines.

    corners = what the top left, top right, bottom left and bottom right mean.
    """
    rows = [row for row in rows if row[x] is not None and row[y] is not None]      # early weeks can have gaps
    if not rows:
        return
    week = max(row["last_week"] for row in rows)
    fig = new_image(title, f"{subtitle}, through Week {week}", credit)
    ax = fig.add_axes([0.13, 0.115, 0.81, 0.725], facecolor=DARK)

    xs, ys = [row[x] for row in rows], [row[y] for row in rows]
    x_room, y_room = (max(xs) - min(xs)) * 0.09, (max(ys) - min(ys)) * 0.14
    ax.set_xlim(min(xs) - x_room, max(xs) + x_room)
    ax.set_ylim(min(ys) - y_room, max(ys) + y_room)
    ax.axvline(sum(xs) / len(xs), color=WHITE, ls="--", lw=2, zorder=1)
    ax.axhline(sum(ys) / len(ys), color=WHITE, ls="--", lw=2, zorder=1)

    for text, (cx, cy) in zip(corners, [(0, 1), (1, 1), (0, 0), (1, 0)]):
        ax.text(0.015 + 0.97 * cx, 0.012 + 0.976 * cy, text, transform=ax.transAxes, fontproperties=HEADING,
                fontsize=24, color=YELLOW, ha="right" if cx else "left", va="top" if cy else "bottom", zorder=2)

    # last names for players. Teams don't need any, because the badges say which team it is
    names = [row.get("qb") or row.get("player") for row in rows]
    lasts = [name.split(".", 1)[-1] for name in names if name]
    labels = [fig.text(0, 0, name if lasts.count(last) > 1 else last, fontproperties=TEXT, fontsize=17, color=WHITE,
                       va="bottom", zorder=5, path_effects=[withStroke(linewidth=4, foreground=DARK)])
              for name, last in zip(names, lasts)]
    sizes = [(box.width, box.height) for box in (label.get_window_extent() for label in labels)]
    best = None
    # crowded charts get smaller badges, and the most crowded ones get smaller names too
    for size, small in [(size, 1) for size in BADGE_SIZES] + [(BADGE_SIZES[-1], 0.85)] * bool(labels):
        spots, farthest = spread_out(ax, xs, ys, size)
        places, crowded = place_names(ax, [(w * small, h * small) for w, h in sizes], ax.transData.transform(spots), size) if labels else ([], 0)
        if best is None or crowded < best[0]:
            best = crowded, size, spots, places, small
        if farthest <= size / 2 and crowded < 50:
            best = crowded, size, spots, places, small
            break
    if not labels:      # no names to fit, so the last size it tried is the one
        best = 0, size, spots, places, 1
    _, size, spots, places, small = best
    for row, spot in zip(rows, spots):
        add_badge(ax, row["team"], *spot, size)
    for label, place in zip(labels, places):
        label.set(position=fig.transFigure.inverted().transform(place), fontsize=17 * small)

    ax.xaxis.set_major_formatter(x_format)
    ax.yaxis.set_major_formatter(y_format)
    ax.locator_params(nbins=6, steps=[1, 2, 5, 10])
    style_axes(ax, x_title, y_title)
    save(fig, name)


def heat_map(ax, values, texts, low, high, size):
    """Colors a grid from low (dark) to high (yellow) and writes the number in each box.

    A value of None leaves the box empty.
    """
    for i, line in enumerate(values):
        for j, value in enumerate(line):
            if value is None:
                continue
            level = min(max((value - low) / (high - low), 0.0), 1.0)      # a whole 1 would pick the wrong color
            ax.add_patch(Rectangle((j, i), 1, 1, facecolor=HEAT(level), edgecolor=BLUE, lw=2.5))
            ax.text(j + 0.5, i + 0.52, texts[i][j], fontproperties=TEXT, fontsize=size,
                    color="#0b2236" if level > 0.45 else WHITE, ha="center", va="center")
    ax.set(xlim=(0, len(values[0])), ylim=(len(values), 0), facecolor=BLUE)
    ax.tick_params(colors=WHITE, length=0)
    ax.spines[:].set_visible(False)


def heat_labels(ax, columns, rows, size):
    """Writes the column names under the grid and the row names to its left."""
    ax.set_xticks([j + 0.5 for j in range(len(columns))], columns, fontproperties=TEXT, fontsize=size)
    ax.set_yticks([i + 0.5 for i in range(len(rows))], rows, fontproperties=TEXT, fontsize=size)


def fourth_down_map(name, rows):
    """Three football fields: how often teams go for it, punt and kick from each spot."""
    if not rows:
        return
    fig = new_image("What happens on 4th down?",
                    f"How often teams pick each option, through Week {rows[0]['last_week']}", CREDIT)
    cells = {(row["distance"], row["field_zone"]): row for row in rows}
    for bottom, key, heading in [(0.635, "go_rate", "Go for it"), (0.363, "punt_rate", "Punt"),
                                 (0.091, "field_goal_rate", "Field goal")]:
        ax = fig.add_axes([0.13, bottom, 0.81, 0.19])
        values = [[cells[i, j][key] if (i, j) in cells else None for j in range(10)] for i in range(5)]
        texts = [[f"{value:.0%}" if value is not None else "" for value in line] for line in values]
        heat_map(ax, values, texts, 0, 1, 19)
        heat_labels(ax, [], ["4th & 1", "2-3", "4-6", "7-10", "11+"], 19)
        # yard lines, like on the field
        ax.set_xticks(range(11), ["Own\ngoal", 10, 20, 30, 40, 50, 40, 30, 20, 10, "Opp.\ngoal"],
                      fontproperties=TEXT, fontsize=17)
        ax.set_title(heading, fontproperties=HEADING, fontsize=26, color=YELLOW, loc="left", pad=6)
    save(fig, name)


def team_labels(ax, teams, columns):
    """Wide badges to the left of a grid, because square ones would be too small to read there."""
    for i, team in enumerate(teams):
        badge = BADGES[team]
        color, chalk = badge[150, 6], np.median(badge[100:200, 18], axis=0)      # its background and its outline
        ax.add_patch(Rectangle((-0.13 * columns, i + 0.07), 0.115 * columns, 0.86, clip_on=False,
                               facecolor=color, edgecolor=chalk, lw=1.5))
        ax.text(-0.0725 * columns, i + 0.52, team, fontproperties=TEXT, fontsize=18, color=chalk, ha="center",
                va="center")


def halves(name, teams):
    """Splits a chart of all 32 teams into two images, name_1 and name_2, so the words are big enough on a phone."""
    middle = (len(teams) + 1) // 2
    return [(f"{name}_1", teams[:middle]), (f"{name}_2", teams[middle:])]


def team_map(name, rows, title, subtitle, columns, number, credit, everyone=None, size=17):
    """One row per team. Each column has its own color scale, so its highest number is the brightest.

    everyone = all the teams, when rows is only some of them, so the colors match between two images.
    """
    if not rows:
        return
    if "last_week" in rows[0]:
        subtitle += f", through Week {max(row['last_week'] for row in rows)}"
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.16, 0.05, 0.78, 0.755 if any("\n" in title for title in columns.values()) else 0.775])
    levels, texts = [], []
    for row in rows:
        levels.append([])
        texts.append([])
        for key in columns:
            values = [other[key] for other in everyone or rows if other[key] is not None]
            missing = row[key] is None
            levels[-1].append(None if missing else (row[key] - min(values)) / ((max(values) - min(values)) or 1))
            texts[-1].append("" if missing else number.format(row[key]))
    heat_map(ax, levels, texts, 0, 1, size)
    heat_labels(ax, columns.values(), [], 18)
    ax.xaxis.tick_top()
    team_labels(ax, [row["team"] for row in rows], len(columns))
    save(fig, name)


def week_map(name, rows, title, subtitle, columns, credit):
    """One row per week. Each column has its own color scale, so its highest number is the brightest."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.19, 0.05, 0.75, 0.775])
    ranges = {key: (min(row[key] for row in rows), max(row[key] for row in rows)) for key in columns}
    heat_map(ax, [[(row[key] - low) / ((high - low) or 1) for key, (low, high) in ranges.items()] for row in rows],
             [[f"{row[key]:.1f}" for key in columns] for row in rows], 0, 1, 22)
    heat_labels(ax, columns.values(), [f"Week {row['week']}" for row in rows], 21)
    ax.xaxis.tick_top()
    save(fig, name)


def season_map(name, rows):
    """Every team's season: one box per game, yellow for wins and dark for losses. Best teams first."""
    if not rows:
        return
    last = max(row["week"] for row in rows)
    cells = {(row["team"], row["week"]): row["margin"] for row in rows}
    teams = sorted({row["team"] for row in rows},
                   key=lambda team: -sum(margin for (one, _), margin in cells.items() if one == team))
    for (image, group), title in zip(halves(name, teams), ["The best 16, game by game", "The other 16, game by game"]):
        fig = new_image(title, f"Points won or lost by, through Week {last}. Blank = no game", CREDIT)
        ax = fig.add_axes([0.16, 0.05, 0.78, 0.775])
        values = [[cells.get((team, week)) for week in range(1, last + 1)] for team in group]
        heat_map(ax, values, [["" if value is None else f"{value:+d}" if value else "0" for value in line]
                              for line in values], -21, 21, 20)
        heat_labels(ax, range(1, last + 1), [], 20)
        ax.xaxis.tick_top()
        team_labels(ax, group, last)
        save(fig, image)


def above_below(name, rows, title, subtitle, credit, number="{:+.1f}"):
    """Bars to the right for teams above zero and to the left for teams below it. Needs a value and a note per row."""
    if not rows:
        return
    rows = sorted(({**row, "value": round(row["value"], 1) + 0.0} for row in rows), key=lambda row: -row["value"])
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.06, 0.05, 0.88, 0.815], facecolor=DARK)
    longest = max(abs(row["value"]) for row in rows)
    big = 1.4 if len(rows) <= 10 else 1
    ax.set(xlim=(-1.45 * longest, 1.45 * longest), ylim=(len(rows) - 0.4, -0.6), xticks=[], yticks=[])
    ax.spines[:].set_visible(False)
    for i, row in enumerate(rows):
        side = 1 if row["value"] >= 0 else -1
        ax.barh(i, row["value"], height=0.74, color=GREEN if side > 0 else RED)
        if "team" in row:
            add_badge(ax, row["team"], -side * 0.075 * longest, i, 33)
        ax.text(-side * (0.16 if "team" in row else 0.04) * longest, i + 0.03, row["note"], fontproperties=TEXT, fontsize=16 * big, color=WHITE,
                ha="right" if side > 0 else "left", va="center")
        ax.text(row["value"] + side * 0.03 * longest, i + 0.03, number.format(row["value"]) if row["value"] else "0", fontproperties=TEXT,
                fontsize=18 * big, color=WHITE, ha="left" if side > 0 else "right", va="center")
    ax.axvline(0, color=WHITE, lw=2)
    save(fig, name)


def by_position(rows):
    """Splits rows into one list per position, in the same order."""
    groups = defaultdict(list)
    for row in rows:
        groups[row["position"]].append(row)
    return groups


def by_team(rows):
    """Groups the rows of team_games.sql into one list per team."""
    teams = {}
    for row in rows:
        teams.setdefault(row["team"], []).append(row)
    return teams


def throw_maps(name, rows):
    """A small field for each quarterback, with the share of his passes that go to each spot."""
    if not rows:
        return
    first, last = [row["qb"].split(".", 1)[-1] for row in (rows[0], rows[-1])]
    fig = new_image("Where do QBs throw?", f"{first} to {last}. Share of passes by yards downfield, through Week "
                                           f"{max(row['last_week'] for row in rows)}", CREDIT)
    top = max(row["share"] for row in rows)
    for n, passer in enumerate(dict.fromkeys(row["passer_id"] for row in rows)):
        throws = [row for row in rows if row["passer_id"] == passer]
        cells = {(row["depth"], row["side"]): row["share"] for row in throws}
        ax = fig.add_axes([0.105 + 0.222 * (n % 4), 0.67 - 0.196 * (n // 4), 0.2, 0.135])
        values = [[cells.get((depth, side), 0) for side in ["left", "middle", "right"]] for depth in range(4)]
        heat_map(ax, values, [[f"{value:.0%}" for value in line] for line in values], 0, top, 17)
        heat_labels(ax, ["Left", "Middle", "Right"] if n >= 12 else [],
                    ["20+", "10-19", "0-9", "Behind"] if n % 4 == 0 else [], 15)
        add_badge(ax, throws[0]["team"], 0.24, -0.45, 40)
        ax.text(0.57, -0.42, throws[0]["qb"], fontproperties=TEXT, fontsize=20, color=WHITE, va="center")
    save(fig, name)


def round_map(name, rows):
    """How much rookies play, by draft round and position."""
    if not rows:
        return
    fig = new_image("Which picks play right away?", f"Average share of snaps, through Week {rows[0]['last_week']}. "
                                                    "Blank = fewer than two players", ROOKIE_CREDIT)
    positions = ["QB", "RB", "WR", "TE", "OL", "DL", "LB", "DB"]
    cells = {(row["draft_round"], row["position"]): row["season_share"] for row in rows}
    values = [[cells.get((number, position)) for position in positions] for number in range(1, 9)]
    ax = fig.add_axes([0.16, 0.08, 0.78, 0.745])
    heat_map(ax, values, [["" if value is None else f"{value:.0%}" for value in line] for line in values],
             0, max(cells.values()), 25)
    heat_labels(ax, positions, [f"Round {number}" for number in range(1, 8)] + ["Undrafted"], 21)
    ax.xaxis.tick_top()
    save(fig, name)


def lead_map(name, rows):
    """How often the leader wins, by size of the lead and quarter."""
    if not rows:
        return
    fig = new_image("How safe is a lead?", "How often the team ahead wins this season", CREDIT)
    ax = fig.add_axes([0.26, 0.09, 0.68, 0.70])
    values = [[row[quarter] for quarter in ("q1", "q2", "q3")] for row in rows]
    heat_map(ax, values, [["" if value is None else f"{value:.0%}" for value in line] for line in values], 0.4, 1, 34)
    heat_labels(ax, ["After\n1st quarter", "At\nhalftime", "After\n3rd quarter"], [f"Up {row['name']}" for row in rows], 24)
    ax.xaxis.tick_top()
    save(fig, name)


def snap_lists(name, rows):
    """The rookies with the most snaps, next to the ones who hardly leave the field."""
    if not rows:
        return
    week = rows[0]["last_week"]
    steady = [row for row in rows if row["games"] >= week / 2]
    fig = new_image("Rookies who never sit", f"Through Week {week}. Share counts only the games he played, "
                                             f"{(week + 1) // 2} or more", ROOKIE_CREDIT)
    ax = fig.add_axes([0, 0.055, 1, 0.8])
    ax.set(xlim=(0, 1080), ylim=(1080, 0))
    ax.axis("off")
    for left, heading, key, number, group in [
            (40, "Most snaps", "snaps", "{:,}", rows),
            (555, "Highest share of snaps", "game_share", "{:.1%}",
             sorted(steady, key=lambda row: (-row["game_share"], -row["snaps"])))]:
        ax.text(left + 4, 26, heading, fontproperties=HEADING, fontsize=30, color=YELLOW, va="center")
        for i, row in enumerate(group[:15]):
            middle = 98 + 66 * i
            ax.add_patch(Rectangle((left, middle - 30), 485, 60, color=DARK))
            add_badge(ax, row["team"], left + 36, middle, 48)
            ax.text(left + 72, middle, f"{row['player']}, {row['position']}", fontproperties=TEXT, fontsize=22,
                    color=WHITE, va="center")
            ax.text(left + 468, middle, number.format(row[key]), fontproperties=TEXT, fontsize=24, color=WHITE,
                    ha="right", va="center")
    save(fig, name)


def rookie_bars(name, rows, title, stats):
    """One panel per stat: the best rookies as bars, and the average player as a dashed line."""
    if not rows:
        return
    fig = new_image(title, f"Per game, through Week {rows[0]['last_week']}. Dashed line = average at the position",
                    ROOKIE_CREDIT)
    for n, (stat, heading) in enumerate(stats.items()):
        group = [row for row in rows if row["stat"] == stat]
        if not group:
            continue
        ax = fig.add_axes([0.05 + 0.475 * (n % 2), 0.485 - 0.405 * (n // 2), 0.425, 0.335], facecolor=DARK)
        average = group[0]["average"]
        longest = max(average, group[0]["value"])
        ax.set(xlim=(0, longest * 1.2), ylim=(5, 0), xticks=[], yticks=[])
        ax.spines[:].set_visible(False)
        ax.set_title(heading, fontproperties=HEADING, fontsize=25, color=YELLOW, loc="left", pad=8)
        ax.text(1, -0.045, f"Average {average:.1f}", transform=ax.transAxes, fontproperties=TEXT, fontsize=18,
                color=WHITE, ha="right", va="center")
        for i, row in enumerate(group):
            ax.add_patch(Rectangle((0, i + 0.1), row["value"], 0.8, color=GREEN if row["value"] >= average else RED))
            add_badge(ax, row["team"], longest * 0.065, i + 0.5, 44)
            for x, text, side in [(0.135, row["player"], "left"), (1.17, f"{row['value']:.1f}", "right")]:
                ax.text(longest * x, i + 0.52, text, fontproperties=TEXT, fontsize=21, color=WHITE, ha=side, va="center",
                        zorder=5, path_effects=[withStroke(linewidth=4, foreground=DARK)])
        ax.axvline(average, color=WHITE, ls="--", lw=3, zorder=4)
    save(fig, name)


def decimals_needed(rows):
    """Quarterbacks score fractions of a point; defenses and kickers don't."""
    return 1 if any(row["actual"] % 1 for row in rows) else 0


def place_names(ax, sizes, spots, badge):
    """Finds a place for each name beside its badge, on whichever side is the least crowded.

    Returns the bottom left corner of each name, and how many pixels still overlap.
    """
    radius = badge / 2
    badges = [(px - radius, py - radius, px + radius, py + radius) for px, py in spots]
    left, bottom, right, top = ax.get_window_extent().extents

    def crowding(place, size, taken):
        x, y, x2, y2 = place[0] - 2, place[1], place[0] + size[0] + 2, place[1] + size[1]
        overlap = sum(max(0, min(x2, b[2]) - max(x, b[0])) * max(0, min(y2, b[3]) - max(y, b[1])) for b in taken)
        return overlap + 10000 * (x < left or x2 > right or y < bottom or y2 > top)

    def left_over(places):
        return sum(crowding(place, sizes[i], badges + [(x, y, x + sizes[j][0], y + sizes[j][1])
                                                       for j, (x, y) in enumerate(places) if j != i])
                   for i, place in enumerate(places))

    best = None
    center = [sum(axis) / len(spots) for axis in zip(*spots)]
    by_distance = sorted(range(len(spots)), key=lambda i: math.dist(spots[i], center))
    # whoever picks first gets the best place, so try a few orders: as given, from the middle, and from the outside
    for order in (range(len(spots)), by_distance, by_distance[::-1]):
        places = [None] * len(spots)
        # later rounds move a name again, now that all the other names have a place
        for i in [*order] * 6:
            (w, h), (px, py) = sizes[i], spots[i]
            below, above, middle = py - radius - h, py + radius, py - h / 2
            choices = [(px - w / 2, below), (px - w / 2, above), (px + radius + 3, middle), (px - radius - 3 - w, middle),
                       (px + radius * 0.7, below + h * 0.3), (px - radius * 0.7 - w, below + h * 0.3),
                       (px + radius * 0.7, above - h * 0.3), (px - radius * 0.7 - w, above - h * 0.3)]
            choices += [(px - w * part, y) for part in (0.3, 0.7, 0.15, 0.85, 0, 1) for y in (below, above)]
            choices += [(x, middle + move) for move in (h * 0.4, -h * 0.4) for x in (px + radius + 3, px - radius - 3 - w)]
            taken = badges + [(x, y, x + sizes[j][0], y + sizes[j][1])
                              for j, (x, y) in ((j, place) for j, place in enumerate(places) if place and j != i)]
            places[i] = min(choices, key=lambda choice: crowding(choice, (w, h), taken))
        crowded = left_over(places)
        if best is None or crowded < best[1]:
            best = places, crowded
        if crowded < 1:
            break
    return best


def results(name, rows, title, credit, season=False):
    """Three lists side by side: who beat our prediction, who was close, and who fell short."""
    if not rows:
        return
    rows = [row for row in rows if row["week"] == rows[0]["week"]]      # newest week only
    miss = sum(abs(row["difference"]) for row in rows) / len(rows)

    def limit(row):      # in points. A whole season has more room to miss, so there it's 10% of the prediction
        return row["predicted"] / 10 if season else CLOSE
    over = [row for row in rows if row["difference"] > limit(row)]
    close = [row for row in rows if abs(row["difference"]) <= limit(row)]
    under = [row for row in rows if row["difference"] < -limit(row)][::-1]      # biggest miss first
    subtitle = (f"Weeks {min(row['first_week'] for row in rows)} to {rows[0]['week']} added up. {len(close)} of "
                f"{len(rows)} were within 10%, average miss {miss:.0f}" if season else
                f"Week {rows[0]['week']} predicted vs. real points. {len(close)} of {len(rows)} were within "
                f"{CLOSE}, average miss {miss:.1f}")
    within = "Within 10%" if season else f"Within {CLOSE} points"
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0, 0.055, 1, 0.8])
    ax.set(xlim=(0, 1080), ylim=(1080, 0))
    ax.axis("off")
    decimals = 0 if season else decimals_needed(rows)
    before = 0 if season else 1      # decimals in our predictions
    step = min(890 / max(len(over), len(close), len(under)), 62)

    for left, heading, group, color in [(30, "Overperformed", over, GREEN), (375, within, close, AMBER),
                                        (720, "Underperformed", under, RED)]:
        ax.text(left + 4, 22, heading, fontproperties=HEADING, fontsize=26, color=YELLOW, va="center")
        for offset, column in [(203, "Pred."), (257, "Actual"), (318, "+/-")]:
            ax.text(left + offset, 66, column, fontproperties=TEXT, fontsize=13, color=WHITE, ha="right", va="center")
        for i, row in enumerate(group):
            middle = 88 + step * (i + 0.5)
            ax.add_patch(Rectangle((left, middle - step / 2 + 2), 330, step - 4, color=DARK))
            add_badge(ax, row["team"], left + 24, middle, min(step * 0.88, 40))
            player = row["name"].removeprefix(row["team"] + " ")
            ax.text(left + 50, middle, player, fontproperties=TEXT, fontsize=min(16, 180 / len(player)), color=WHITE, va="center")
            ax.add_patch(Rectangle((left + 262, middle - step / 2 + 7), 62, step - 14, color=color))
            for offset, value in [(203, f"{row['predicted']:.{before}f}"), (256, f"{row['actual']:.{decimals}f}"),
                                  (319, f"{round(row['difference'], before) + 0.0:+.{before}f}")]:
                ax.text(left + offset, middle, value, fontproperties=TEXT, fontsize=18, color=WHITE,
                        ha="right", va="center")

    predicted, actual = sum(row["predicted"] for row in rows), sum(row["actual"] for row in rows)
    ax.add_patch(Rectangle((40, 1000), 1000, 68, facecolor="none", edgecolor=WHITE, lw=2, ls="--"))
    ax.text(64, 1034, "Total", fontproperties=HEADING, fontsize=30, color=YELLOW, va="center")
    for x, text in [(400, f"Predicted {predicted:,.{before}f}"), (670, f"Actual {actual:,.{decimals}f}"),
                    (1016, f"Difference {actual - predicted:+.{before}f}")]:
        ax.text(x, 1034, text, fontproperties=TEXT, fontsize=25, color=WHITE, ha="right", va="center")
    save(fig, name)


def week_axes(ax, values, y_title):
    """Finishes a chart with weeks along the bottom and two labeled lines."""
    room = max(values) - min(values)
    ax.set_ylim(max(0, min(values) - room * 0.3), max(values) + room * 0.3)
    ax.legend(loc="upper center", ncols=2, prop=TEXT, labelcolor=WHITE, frameon=False, handlelength=2.6)
    plt.setp(ax.get_legend().get_texts(), fontsize=24)
    ax.xaxis.set_major_locator(matplotlib.ticker.MaxNLocator(integer=True, nbins=9))
    ax.yaxis.set_major_locator(matplotlib.ticker.MaxNLocator(nbins=6))
    ax.grid(axis="y", color=WHITE, alpha=0.18, lw=1)
    ax.set_axisbelow(True)
    style_axes(ax, "Week", y_title)


def weekly_totals(name, rows, title, credit):
    """Two lines: all the points we predicted each week, and all the points really scored."""
    if not rows:
        return
    weeks = sorted({row["week"] for row in rows})
    totals = {key: [sum(row[key] for row in rows if row["week"] == week) for week in weeks]
              for key in ["predicted", "actual"]}
    season = {key: sum(values) for key, values in totals.items()}
    fig = new_image(title, f"Season so far: {season['predicted']:,.0f} predicted, {season['actual']:,.0f} actual", credit)
    ax = fig.add_axes([0.13, 0.115, 0.81, 0.725], facecolor=DARK)

    for key, color, dashes in [("actual", WHITE, "-"), ("predicted", YELLOW, "--")]:
        ax.plot(weeks, totals[key], dashes, color=color, label=key.capitalize(), **LINE)
    week_axes(ax, totals["predicted"] + totals["actual"], "Total fantasy points")
    save(fig, name)


def chalk_bar(ax, y, value, thick):
    """A bar colored in with the side of a piece of chalk, for bars that have no team color."""
    (left, top), (right, bottom) = ax.transData.transform([(0, y - thick / 2), (value, y + thick / 2)])
    wide, high = max(int(right - left), 8), int(top - bottom)
    dust = np.random.default_rng(7)      # the same dust every time, so an unchanged chart stays the same file
    grain = dust.random((high, wide))
    across, down = np.meshgrid(np.arange(wide), np.arange(high))
    wobble = 5 * np.sin(across / 47) + 3 * np.sin(down / 9 + across / 83)
    strokes = 0.5 + 0.5 * np.sin((across + 0.7 * down + wobble) / 2.6)      # slanted strokes, close together
    chalk = 0.45 + 0.4 * strokes - 0.45 * (grain > 0.72)
    edge = np.minimum.reduce([across, wide - 1 - across, down, high - 1 - down])
    chalk = np.where(edge < 4, 0.95 - 0.6 * (grain > 0.7), chalk) * (edge >= 2 * dust.random((high, wide)))      # a rough outline
    picture = np.ones((high, wide, 4))
    picture[..., 3] = np.clip(chalk, 0, 1)
    ax.imshow(picture, extent=(0, value, y + thick / 2, y - thick / 2), aspect="auto", interpolation="nearest")


def bar_list(name, rows, title, subtitle, credit, number="{:.1f}"):
    """Bars from top to bottom, with a name and a note for each. Needs a name, note and value per row.

    A row with a team gets its badge and color. Other rows get their "color", or chalk if they have none.
    A "label" is written instead of the value. A row with "moved" gets an arrow for the places gained or lost.
    A second team in "also" gets a badge next to the first one. A "place" is written in yellow instead of 1, 2, 3.
    """
    if not rows:
        return
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.06, 0.075, 0.88, 0.79], facecolor=DARK)
    top = max(row.get("top", row["value"]) for row in rows)      # "top" keeps the same scale on every slide
    ranked = "team" in rows[0]
    indent = (74 if rows[-1].get("place", 0) >= 20 else 64) if ranked else 12      # pixels before the name, with room for the place
    texts = []
    for i, row in enumerate(rows):
        texts.append(ax.text(0, i - 0.02, row["name"], fontproperties=TEXT, fontsize=24, color=WHITE, va="bottom"))
        texts.append(ax.text(0, i + 0.02, row["note"], fontproperties=TEXT, fontsize=18, color=WHITE, va="top"))
    # the longest name or note decides where the bars start, and arrows need room on the right
    left = max(246, indent + 14 + max(text.get_window_extent().width for text in texts))
    right = 250 if any(row.get("moved") for row in rows) else 180 if any(row.get("also") for row in rows) else 117
    pixel = top / (950.4 - left - right)
    ax.set(xlim=(-left * pixel, top + right * pixel), ylim=(len(rows) - 0.4, -0.6), xticks=[], yticks=[])
    ax.spines[:].set_visible(False)
    for text in texts:
        text.set_x((indent - left) * pixel)
    thick = 0.62 if len(rows) >= 8 else 0.4      # a few rows would make very fat bars
    for i, row in enumerate(rows):
        value = row["value"]
        if ranked:
            badge = BADGES[row["team"]]
            color = np.median(badge[60:-60, 60:-60, :3], axis=(0, 1))
            ax.text((12 - left) * pixel, i, row.get("place", i + 1), fontproperties=HEADING, fontsize=30, color=YELLOW, va="center")
        color = color if ranked else row.get("color")
        if color is None:
            chalk_bar(ax, i, value, thick)
        else:
            ax.barh(i, value, height=thick, color=color, edgecolor=WHITE, lw=1.5)
        if ranked:
            add_badge(ax, row["team"], value, i, 56)
        if row.get("also"):
            add_badge(ax, row["also"], value + 60 * pixel, i, 56)
        ax.text(value + (95 if row.get("also") else 35 if ranked else 12) * pixel, i, row.get("label") or number.format(value), fontproperties=TEXT, fontsize=25,
                color=WHITE, va="center")
        if row.get("moved"):
            up = row["moved"] > 0
            ax.plot(top + (right - 62) * pixel, i, marker="^" if up else "v", ms=15, color="#7ee0a1" if up else "#ff9c9c")
            ax.text(top + (right - 42) * pixel, i, abs(row["moved"]), fontproperties=TEXT, fontsize=22, color=WHITE, va="center")
    save(fig, name)


def rankings(name, rows, title, credit):
    """Bars for the ten best predictions for the coming week."""
    best = []
    for row in rows[:10]:      # none when the season is over
        player = row.get("qb") or row.get("kicker") or row.get("player")
        best.append({"team": row["team"], "name": player.split(".", 1)[-1] if player else row["team"],
                     "note": row["matchup"], "value": row["predicted_points"]})
    bar_list(name, best, title,
             "Predicted fantasy points, " + ("our ten best" if len(rows) >= 10 else "everyone still playing"), credit)


def hits_map(name, rows, positions, credit):
    """One row per week and one column per position: how many of our top 10s finished in the top 10."""
    if not rows:
        return
    right = sum(row[key] or 0 for row in rows for key in positions)
    picks = 10 * sum(row[key] is not None for row in rows for key in positions)
    fig = new_image("How good are our top 10s?", f"How many of our ten finished in the top 10. {right / picks:.0%} did", credit)
    ax = fig.add_axes([0.16, 0.075, 0.78, 0.75])
    values = [[row[key] for key in positions] for row in rows]
    heat_map(ax, values, [["" if value is None else str(value) for value in line] for line in values], 0, 10, 24)
    heat_labels(ax, positions.values(), [f"Week {row['week']}" for row in rows], 20)
    ax.xaxis.tick_top()
    save(fig, name)


def race(name, rows, title, subtitle, y_title, credit):
    """One line per player, with his badge and name at the end. Needs place, player, team, week and yards.

    week can also be a season, such as 2026.
    """
    weeks = sorted({row["week"] for row in rows})
    if len(weeks) < 2:
        return
    by_season = weeks[0] > 100
    fig = new_image(title, subtitle if by_season else f"{subtitle}, through Week {weeks[-1]}", credit)
    ax = fig.add_axes([0.13, 0.115, 0.61, 0.725], facecolor=DARK)
    top = max(row["yards"] for row in rows) * 1.08 or 1
    ax.set(xlim=(weeks[0] - 0.3, weeks[-1] + 0.3), ylim=(min(0, min(row["yards"] for row in rows) * 1.08), top))
    label = top * 1.1      # each label sits at the end of its line, or below the one above it
    for place, color in enumerate([YELLOW, WHITE, "#ff9c9c", "#7ee0a1"], start=1):
        line = [row for row in rows if row["place"] == place]
        if not line:
            continue
        ax.plot(weeks, [row["yards"] for row in line], color=color, **LINE)
        label = min(line[-1]["yards"], label - (top - ax.get_ylim()[0]) * 0.09)
        end = weeks[-1] + 0.3 + (weeks[-1] - weeks[0]) * 0.065
        add_badge(ax, line[0]["team"], end, label, 44)
        ax.text(end + (weeks[-1] - weeks[0]) * 0.05, label, f"{line[0]['player']}\n{line[-1]['yards']:,.{0 if line[-1]['yards'] == int(line[-1]['yards']) or not by_season else 1}f}", fontproperties=TEXT,
                fontsize=20, color=color, va="center", linespacing=1.05)
    ax.xaxis.set_major_locator(matplotlib.ticker.MaxNLocator(integer=True, nbins=9))
    ax.yaxis.set_major_locator(matplotlib.ticker.MaxNLocator(integer=True, nbins=9))
    ax.yaxis.set_major_formatter("{x:,.0f}")
    ax.grid(axis="y", color=WHITE, alpha=0.18, lw=1)
    ax.set_axisbelow(True)
    style_axes(ax, "Season" if by_season else "Week", y_title)
    save(fig, name)


def split_bars(name, rows, title, subtitle, credit):
    """One bar per position, split into how often it fell short of our prediction, was close, and beat it."""
    if not rows:
        return
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.06, 0.12, 0.88, 0.72], facecolor=DARK)
    ax.set(xlim=(-0.36, 1.03), ylim=(len(rows) - 0.45, -0.55), xticks=[], yticks=[])
    ax.spines[:].set_visible(False)
    for i, row in enumerate(rows):
        ax.text(-0.33, i - 0.02, row["name"], fontproperties=TEXT, fontsize=24, color=WHITE, va="bottom")
        ax.text(-0.33, i + 0.04, f"Average miss {row['miss']:.1f}", fontproperties=TEXT, fontsize=18, color=WHITE, va="top")
        start = 0
        for key, color in [("under", RED), ("close", AMBER), ("over", GREEN)]:
            ax.barh(i, row[key], left=start, height=0.62, color=color, edgecolor=WHITE, lw=1.5)
            ax.text(start + row[key] / 2, i, f"{row[key]:.0%}", fontproperties=TEXT, fontsize=24, color=WHITE, ha="center", va="center")
            start += row[key]
    for x, label, color in [(0.3, "Fell short", RED), (0.53, "Within 5 points", AMBER), (0.8, "Beat it", GREEN)]:
        fig.patches.append(Rectangle((x, 0.079), 0.024, 0.0192, transform=fig.transFigure, facecolor=color, edgecolor=WHITE, lw=1.5))
        fig.text(x + 0.034, 0.089, label, fontproperties=TEXT, fontsize=20, color=WHITE, va="center")
    save(fig, name)


def share_bars(name, rows, titles, subtitle, credit):
    """One bar per team, split into its top players' shares. Teams that lean on one player the most come first."""
    if not rows:
        return
    teams = by_team(rows)
    longest = max(sum(row["share"] for row in group) for group in teams.values()) * 1.01
    order = sorted(teams, key=lambda team: -teams[team][0]["share"])
    for (image, group), title in zip(halves(name, order), titles):
        fig = new_image(title, f"{subtitle}, through Week {rows[0]['last_week']}", credit)
        ax = fig.add_axes([0.16, 0.05, 0.78, 0.815], facecolor=DARK)
        ax.set(xlim=(0, longest), ylim=(len(group), 0), xticks=[], yticks=[])
        ax.spines[:].set_visible(False)
        for i, team in enumerate(group):
            start = 0
            for row, color, ink in zip(teams[team], [YELLOW, "#8fb8a0", "#4f86b5"], ["#0b2236", "#0b2236", WHITE]):
                ax.add_patch(Rectangle((start, i + 0.06), row["share"], 0.88, facecolor=color, edgecolor=DARK, lw=1.5))
                room = row["share"] / longest * 842 - 8      # pixels inside the box
                for text in [f"{row['player']} {row['share']:.0%}", f"{row['player']}\n{row['share']:.0%}", row["player"],
                             f"{row['share']:.0%}"]:
                    label = ax.text(start + row["share"] / 2, i + 0.52, text, fontproperties=TEXT, fontsize=20,
                                    color=ink, ha="center", va="center", linespacing=0.95)
                    if label.get_window_extent().width <= room:
                        break
                    label.remove()
                start += row["share"]
        team_labels(ax, group, longest)
        save(fig, image)


def schedule_map(name, rows, position, plural, subtitle=""):
    """Every team's opponents by week. Yellow = that defense gives up a lot to the position."""
    if not rows:
        return
    weeks = max(row["week"] for row in rows)
    cells = {(row["team"], row["week"]): row for row in rows}
    allowed = [row["allowed"] for row in rows]
    for (image, group), level in zip(halves(name, list(by_team(rows))), ["easiest", "hardest"]):
        order = f"{level.capitalize()} {'on top' if level == 'easiest' else 'at the bottom'}"
        fig = new_image(f"Who has the {level} {position} schedule?", subtitle.format(order) if subtitle else
                        f"Yellow = gives up a lot to {plural}, through Week {rows[0]['last_week']}. "
                        f"{order}", CREDIT)
        ax = fig.add_axes([0.16, 0.05, 0.78, 0.775])
        grid = [[cells.get((team, week)) for week in range(1, weeks + 1)] for team in group]
        heat_map(ax, [[cell and cell["allowed"] for cell in line] for line in grid],
                 [[cell["opponent"] if cell else "" for cell in line] for line in grid], min(allowed), max(allowed), 18)
        heat_labels(ax, range(1, weeks + 1), [], 20)
        ax.xaxis.tick_top()
        team_labels(ax, group, weeks)
        save(fig, image)


def versus_card(name, left, right, title, subtitle, stats, credit):
    """Two teams or players side by side. stats = (label, key, number format, is lower better) for each line."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0, 0.055, 1, 0.81])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    for x, side in [(250, left), (830, right)]:
        add_badge(ax, side["team"], x, 85, 150)
        ax.text(x, 200, side["name"], fontproperties=HEADING, fontsize=34, color=WHITE, ha="center", va="center")
    ax.text(540, 85, "vs.", fontproperties=HEADING, fontsize=40, color=YELLOW, ha="center", va="center")
    step = 850 / len(stats)
    for i, (label, key, number, low_wins) in enumerate(stats):
        middle = 245 + step * (i + 0.5)
        ax.add_patch(Rectangle((40, middle - step / 2 + 5), 1000, step - 10, color=DARK))
        ax.text(540, middle, label, fontproperties=TEXT, fontsize=25, color=WHITE, ha="center", va="center")
        a, b = [number.format(side[key]).replace("-0.00", "+0.00")
                for side in (left, right)]
        for x, side, other, text in [(250, left, right, a), (830, right, left, b)]:
            if a != b and (side[key] < other[key]) == low_wins:
                ax.add_patch(Rectangle((x - 95, middle - step / 2 + 14), 190, step - 28, color=GREEN))
            ax.text(x, middle, text, fontproperties=TEXT, fontsize=34, color=WHITE, ha="center", va="center")
    save(fig, name)


def lineup(name, rows, title, credit, subtitle="The most fantasy points at every spot"):
    """The best possible fantasy lineup of one week, from QB to defense, with its total at the bottom."""
    if len(rows) < 9:      # a spot without a player
        return
    fig = new_image(title, f"{subtitle} in Week {rows[0]['week']}", credit)
    ax = fig.add_axes([0, 0.05, 1, 0.82])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    for i, row in enumerate(rows):
        middle = 66 + i * 106
        ax.add_patch(Rectangle((65, middle - 45), 950, 90, facecolor=DARK, edgecolor=WHITE, lw=2))
        ax.text(145, middle, row["slot"], fontproperties=HEADING, fontsize=34, color=YELLOW, ha="center", va="center")
        add_badge(ax, row["team"], 272, middle, 76)
        ax.text(338, middle + 5, row["name"], fontproperties=TEXT, fontsize=34, color=WHITE, va="center")
        ax.text(985, middle, f"{row['points']:.1f}", fontproperties=HEADING, fontsize=38, color=WHITE, ha="right", va="center")
    ax.add_patch(Rectangle((65, 975), 950, 100, facecolor=DARK, edgecolor=YELLOW, lw=3))
    ax.text(100, 1025, "Total", fontproperties=HEADING, fontsize=42, color=YELLOW, va="center")
    ax.text(985, 1025, f"{sum(row['points'] for row in rows):.1f}", fontproperties=HEADING, fontsize=50, color=YELLOW, ha="right", va="center")
    save(fig, name)


def division_table(name, rows, title, subtitle, credit):
    """A row per division: its total, then its four teams from best to worst. Green = above zero, red = below."""
    if not rows:
        return
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0, 0.05, 1, 0.82])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    divisions = list(dict.fromkeys(row["division"] for row in rows))
    for i, division in enumerate(divisions):
        teams = [row for row in rows if row["division"] == division]
        middle = 72 + i * 137
        ax.add_patch(Rectangle((65, middle - 61), 950, 122, facecolor=DARK, edgecolor=WHITE, lw=2))
        ax.text(170, middle, f"{teams[0]['total']:+d}" if teams[0]["total"] else "0", fontproperties=HEADING, fontsize=46, color=YELLOW, ha="center", va="center")
        ax.text(350, middle, division.replace(" ", "\n"), fontproperties=TEXT, fontsize=27, color=WHITE, ha="center", va="center", linespacing=1)
        for x, row in zip((502, 645, 788, 931), teams):
            add_badge(ax, row["team"], x, middle - 21, 62)
            ax.add_patch(Rectangle((x - 58, middle + 18), 116, 36, facecolor=GREEN if row["value"] > 0 else RED if row["value"] else BLUE))
            ax.text(x, middle + 38, f"{row['value']:+d}" if row["value"] else "0", fontproperties=TEXT, fontsize=24, color=WHITE, ha="center", va="center")
    save(fig, name)


def team_grid(name, rows, title, subtitle, credit):
    """Every team in boxes, from most to fewest points."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0, 0.05, 1, 0.82])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    for i, row in enumerate(rows):
        x, y = 65 + i % 4 * 241, 12 + i // 4 * 136
        ax.add_patch(Rectangle((x, y), 227, 122, facecolor=DARK, edgecolor=WHITE, lw=2))
        ax.text(x + 12, y + 24, i + 1, fontproperties=TEXT, fontsize=18, color=YELLOW, va="center")
        add_badge(ax, row["team"], x + 74, y + 61, 80)
        ax.text(x + 168, y + 63, f"{row['value']:.1f}", fontproperties=TEXT, fontsize=29, color=WHITE, ha="center", va="center")
    save(fig, name)


def draft_card(name, rows, title, subtitle, credit):
    """One team's fantasy points per game at each position next to the league average. Its worst place gets a yellow box."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0, 0.05, 1, 0.82])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    badge = BADGES[rows[0]["team"]]
    color = np.median(badge[60:-60, 60:-60, :3], axis=(0, 1))
    pixel = 380 / max(max(row["points"], row["average"]) for row in rows)
    need = max(rows, key=lambda row: (row["place"], row["average"] - row["points"]))
    for i, row in enumerate(rows):
        middle = 115 + i * 219
        ax.add_patch(Rectangle((65, middle - 100), 950, 200, facecolor=DARK, edgecolor=YELLOW if row is need else WHITE, lw=5 if row is need else 2))
        ax.text(145, middle, row["position"], fontproperties=HEADING, fontsize=42, color=YELLOW, ha="center", va="center")
        for y, value, words in [(middle - 38, row["points"], row["nick"]), (middle + 48, row["average"], "Average team")]:
            ax.text(228, y - 33, words, fontproperties=TEXT, fontsize=19, color=WHITE, va="center")
            if words == "Average team":
                ax.add_patch(Rectangle((228, y - 17), value * pixel, 34, facecolor=WHITE, alpha=0.75))
            else:
                ax.add_patch(Rectangle((228, y - 17), max(value, 0) * pixel, 34, facecolor=color, edgecolor=WHITE, lw=1.5))
            ax.text(240 + max(value, 0) * pixel, y + 2, f"{value:.1f}", fontproperties=TEXT, fontsize=24, color=WHITE, va="center")
        gap = round(row["points"] - row["average"], 1) + 0.0
        ax.text(865, middle - 22, f"{gap:+.1f}" if gap else "0", fontproperties=HEADING, fontsize=50, color="#7ee0a1" if gap > 0 else "#ff9c9c" if gap else WHITE, ha="center", va="center")
        ax.text(865, middle + 38, f"No. {row['place']} of 32", fontproperties=TEXT, fontsize=24, color=WHITE, ha="center", va="center")
    save(fig, name)


def two_sides(name, rows, title, subtitle, credit):
    """Two shares that add up to 100% next to each other: the higher one in green, the lower one in red."""
    if len(rows) != 2:
        return
    fig = new_image(title, subtitle, credit)
    texts = [f"{row['value']:.1%}" for row in rows]
    for i, (row, text) in enumerate(zip(rows, texts)):
        ax = fig.add_axes([0.06 + 0.45 * i, 0.27, 0.43, 0.42], facecolor=DARK)
        ax.set(xlim=(0, 1), ylim=(0, 1), xticks=[], yticks=[])
        ax.spines[:].set(color=WHITE, lw=2)
        color = WHITE if texts[0] == texts[1] else "#7ee0a1" if row["value"] > 0.5 else "#ff9c9c"
        ax.text(0.5, 0.82, row["name"], fontproperties=TEXT, fontsize=34, color=WHITE, ha="center", va="center")
        ax.text(0.5, 0.48, text, fontproperties=HEADING, fontsize=82, color=color, ha="center", va="center")
        ax.text(0.5, 0.17, row["note"], fontproperties=TEXT, fontsize=26, color=WHITE, ha="center", va="center")
    save(fig, name)


def needs_map(name, rows, jobs, title, subtitle, credit, picks=None):
    """A row per team and a column per job, yellow where the team is worst. Shows its place, or how many picks it spent there."""
    if not rows:
        return
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.16, 0.05, 0.78, 0.755])
    heat_map(ax, [[(row[job] - 1) / 31 for job in jobs] for row in rows],
             [[str(row[job]) if picks is None else str(picks.get((row["team"], job), "")) for job in jobs] for row in rows], 0, 1, 24 if len(rows) <= 16 else 18)
    heat_labels(ax, jobs.values(), [], 20)
    ax.xaxis.tick_top()
    team_labels(ax, [row["team"] for row in rows], len(jobs))
    save(fig, name)


def division_card(name, teams, everyone, title, subtitle, stats, credit):
    """The four teams of a division side by side. Yellow = near the top of the league. stats = (label, key, format, is lower better)."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.30, 0.055, 0.64, 0.68])
    levels = []
    for _, key, _, low in stats:
        order = sorted((team[key] for team in everyone), reverse=not low)
        levels.append([1 - order.index(team[key]) / (len(order) - 1) for team in teams])
    heat_map(ax, levels, [[number.format(team[key]) for team in teams] for _, key, number, _ in stats], 0, 1, 30)
    heat_labels(ax, [], [label for label, *_ in stats], 24)
    ax.set_xticks([])
    top = fig.add_axes([0.30, 0.74, 0.64, 0.12])
    top.set(xlim=(0, len(teams)), ylim=(0, 1))
    top.axis("off")
    for i, team in enumerate(teams):
        add_badge(top, team["team"], i + 0.5, 0.45, 100)
    save(fig, name)


def cheat_sheet(name, columns, title, subtitle, credit):
    """The best players at each position in columns, on one page."""
    fig = new_image(title, subtitle, credit)
    ax = fig.add_axes([0.06, 0.05, 0.88, 0.815], facecolor=DARK)
    longest = max(len(rows) for rows in columns.values())
    ax.set(xlim=(0, len(columns)), ylim=(longest + 0.1, -1.1), xticks=[], yticks=[])
    ax.spines[:].set_visible(False)
    for i, (heading, rows) in enumerate(columns.items()):
        ax.text(i + 0.5, -0.5, heading, fontproperties=HEADING, fontsize=26, color=YELLOW, ha="center", va="center")
        if i:
            ax.axvline(i, color=WHITE, alpha=0.4, lw=1)
        for j, row in enumerate(rows):
            add_badge(ax, row["team"], i + 0.14, j + 0.5, 34)
            lasts = [other["player"].split(".", 1)[-1] for other in rows]
            last = row["player"] if lasts.count(lasts[j]) > 1 else lasts[j]
            ax.text(i + 0.26, j + 0.52, f"{row['place']}. {last}", fontproperties=TEXT, fontsize=18 if len(last) <= 10 else 14, color=WHITE, va="center")
    save(fig, name)


def win_chance(name, rows):
    """A line of one team's chance to win, play by play."""
    if not rows:
        return
    game = rows[0]
    home_won = game["home_score"] > game["away_score"]
    winner, loser = [game["home_team"], game["away_team"]][::1 if home_won else -1]
    score = f"{max(game['home_score'], game['away_score'])}-{min(game['home_score'], game['away_score'])}"
    when = {"REG": f"Week {game['week']}", "WC": "Wild card round", "DIV": "Divisional round",
            "CON": "Conference title game", "SB": "Super Bowl"}[game["game_type"]]
    minutes = [row["minute"] for row in rows]
    chance = [row["home_wp"] if home_won else 1 - row["home_wp"] for row in rows]
    minutes.append(max(60, minutes[-1]))
    chance.append(1)
    low = min(chance)
    at = minutes[chance.index(low)]
    fig = new_image("The wildest game of the week", f"{when}: {winner} beat {loser} {score}. {winner}'s chance to win, "
                                                    "play by play", CREDIT)
    ax = fig.add_axes([0.13, 0.115, 0.81, 0.725], facecolor=DARK)
    ax.plot(minutes, chance, color=WHITE, lw=4)
    ax.fill_between(minutes, chance, 0.5, where=[value >= 0.5 for value in chance], color=GREEN, alpha=0.8, interpolate=True)
    ax.fill_between(minutes, chance, 0.5, where=[value <= 0.5 for value in chance], color=RED, alpha=0.8, interpolate=True)
    ax.axhline(0.5, color=WHITE, ls="--", lw=2)
    ax.set(xlim=(0, max(minutes)), ylim=(-0.12, 1.12))
    ax.plot(at, low, "o", ms=16, color=YELLOW, mec=DARK, mew=2, zorder=5)
    side = "right" if at > 30 else "left"
    ax.text(at + (-1.4 if side == "right" else 1.4), low - 0.015, f"Lowest: {low:.1%}", fontproperties=TEXT, fontsize=25,
            color=YELLOW, ha=side, va="top", path_effects=[withStroke(linewidth=4, foreground=DARK)])
    for team, y in [(winner, 1.06), (loser, -0.06)]:
        add_badge(ax, team, max(minutes) * 0.05, y, 60)
    ax.set_xticks([7.5, 22.5, 37.5, 52.5] + ([62] if max(minutes) > 61 else []),
                  ["1st", "2nd", "3rd", "4th"] + (["OT"] if max(minutes) > 61 else []))
    for line in (15, 30, 45, 60):
        ax.axvline(line, color=WHITE, alpha=0.3, lw=1)
    ax.set_yticks([0, 0.25, 0.5, 0.75, 1], ["0%", "25%", "50%", "75%", "100%"])
    style_axes(ax, "Quarter", f"{winner}'s chance to win")
    save(fig, name)


def super_bowls(name, rows):
    """Two columns of final scores, newest first."""
    if not rows:
        return
    fig = new_image("Every Super Bowl score", f"{rows[-1]['year']} to {rows[0]['year']}, by the year it was played. "
                                              "Winner on the left", CREDIT)
    ax = fig.add_axes([0, 0.055, 1, 0.81])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    half = math.ceil(len(rows) / 2)
    step = 1090 / half
    for i, row in enumerate(rows):
        x, middle = 40 + 515 * (i // half), 5 + step * (i % half + 0.5)
        ax.add_patch(Rectangle((x, middle - step / 2 + 3), 485, step - 6, color=DARK))
        ax.text(x + 16, middle, row["year"], fontproperties=HEADING, fontsize=27, color=YELLOW, va="center")
        add_badge(ax, row["winner"], x + 150, middle, 58)
        add_badge(ax, row["loser"], x + 437, middle, 58)
        ax.text(x + 232, middle, row["winner_score"], fontproperties=TEXT, fontsize=34, color=WHITE, ha="center", va="center")
        ax.text(x + 293, middle, "-", fontproperties=TEXT, fontsize=30, color=WHITE, ha="center", va="center")
        ax.text(x + 355, middle, row["loser_score"], fontproperties=TEXT, fontsize=34, color=WHITE, ha="center", va="center")
    save(fig, name)


def awards(name, rows, week):
    """One line per award: what it's for, who won, and the number behind it."""
    fig = new_image("Season awards", f"The best of the season, through Week {week}", ROOKIE_CREDIT)
    ax = fig.add_axes([0, 0.055, 1, 0.81])
    ax.set(xlim=(0, 1080), ylim=(1107, 0))
    ax.axis("off")
    step = 1100 / len(rows)
    for i, (award, team, winner, why) in enumerate(rows):
        middle = step * (i + 0.5)
        ax.add_patch(Rectangle((40, middle - step / 2 + 7), 1000, step - 14, color=DARK))
        add_badge(ax, team, 115, middle, 100)
        ax.text(195, middle - 28, award, fontproperties=HEADING, fontsize=28, color=YELLOW, va="center")
        ax.text(195, middle + 24, why, fontproperties=TEXT, fontsize=22, color=WHITE, va="center")
        ax.text(1015, middle, winner, fontproperties=TEXT, fontsize=34, color=WHITE, ha="right", va="center")
    save(fig, name)


# =======================================
# One image per question
# =======================================
if __name__ == "__main__":
    con = sqlite3.connect(FOLDER / "nfl.db")
    con.row_factory = sqlite3.Row
    predict_past_weeks(con, ["def", "k", "qb", "skill"])

    switched = CREDIT + ". Teams that switched kickers are left out"
    defenses, kickers, quarterbacks = [run(con, name) for name in ["def_results", "k_results", "qb_results"]]
    results("def_results", defenses, "Defenses: hits and misses", CREDIT)
    results("k_results", kickers, "Kickers: hits and misses", switched)
    results("qb_results", quarterbacks, "Quarterbacks: hits and misses", CREDIT)
    weekly_totals("def_weekly", defenses, "Defenses, week by week", CREDIT)
    weekly_totals("k_weekly", kickers, "Kickers, week by week", switched)
    weekly_totals("qb_weekly", quarterbacks, "Quarterbacks, week by week", CREDIT)

    for position, plural in [("qb", "quarterbacks"), ("def", "defenses"), ("k", "kickers")]:
        rows = run(con, f"{position}_predictions")
        week = rows[0]["week"] if rows else None
        rankings(f"{position}_rankings", rows, f"Week {week} {plural}",
                 FTN_CREDIT if position != "k" else CREDIT)

    skill = [("RB", "running backs"), ("WR", "receivers"), ("TE", "tight ends")]
    # the newest rosters say who is hurt or has left the team
    out = {row[0] for row in con.execute("SELECT player_id FROM players WHERE status IN ('RES', 'CUT', 'RET', 'DEV')")}
    coming = [row for row in run(con, "skill_predictions") if row["player_id"] not in out]
    for position, plural in skill:
        rankings(f"{position.lower()}_rankings", [row for row in coming if row["position"] == position],
                 f"Week {coming[0]['week']} {plural}" if coming else "", CREDIT + ". Scoring: a full point per catch")

    playoffs = predict_playoffs(con)
    if playoffs:
        for position, plural in [("qb", "quarterbacks"), ("def", "defenses"), ("k", "kickers")]:
            rankings(f"playoff_{position}", playoffs[1][position], f"{playoffs[0]} {plural}",
                     FTN_CREDIT if position != "k" else CREDIT)
        for position, plural in skill:
            rankings(f"playoff_{position.lower()}",
                     [row for row in playoffs[1]["skill"] if row["position"] == position and row["player_id"] not in out],
                     f"{playoffs[0]} {plural}", CREDIT + ". Scoring: a full point per catch")

    # 14 dropbacks a week is the NFL's own cutoff for its passing leaders
    qbs = run(con, "qb_hit_rate")
    qbs = [row for row in qbs if row["dropbacks"] >= 14 * max(q["last_week"] for q in qbs)]
    quadrant("qb_hits", qbs, "hit_rate_not_blitzed", "hit_rate_blitzed",
             "Who gets hit the most?", "How often each QB is sacked or hit",
             "Without a blitz", "When blitzed",
             ["Blitz bothers him", "Always under fire", "Well protected", "Better vs the blitz"],
             FTN_CREDIT)
    quadrant("qb_epa", run(con, "qb_epa_depth"), "throw_depth", "epa_per_dropback",
             "Does throwing far pay off?", "Throw distance and points added per play",
             "Average throw distance, in yards past the line", "Expected points added per dropback",
             ["Short and sweet", "Long and strong", "Short and stuck", "Long shots"],
             CREDIT, x_format="{x:.0f}", y_format="{x:+.2f}")
    quadrant("qb_deep", run(con, "qb_deep"), "deep_rate", "cpoe",
             "Who has the best arm?", "Deep throws and accuracy",
             "Passes thrown 20+ yards downfield", "Completion rate above expected",
             ["Safe and sharp", "Accurate gunslingers", "Short and shaky", "Bombs away"],
             CREDIT, y_format="{x:+.0%}")
    throws = run(con, "qb_throws")
    names = list(dict.fromkeys(row["passer_id"] for row in throws))      # already in order of last name
    for number, half in enumerate([names[:16], names[16:]], 1):
        throw_maps(f"qb_throws_{number}", [row for row in throws if row["passer_id"] in half])

    quadrant("team_epa", run(con, "team_epa"), "offense_epa", "defense_epa",
             "Who is really good?", "Points added per play on each side of the ball",
             "Offense: points added per play", "Defense: points saved per play",
             ["All defense", "Contenders", "Long season", "All offense"], CREDIT,
             x_format="{x:+.2f}", y_format="{x:+.2f}")
    quadrant("team_blitz", run(con, "team_blitz_rate"), "blitz_rate", "sack_rate_blitzed",
             "Whose blitz gets home?", "Every defense's blitzes and sacks",
             "How often they blitz", "Blitzes that end in a sack",
             ["Pick their spots", "Blitz and finish", "Sit back", "All blitz, no sack"], FTN_CREDIT)
    quadrant("red_zone", run(con, "red_zone"), "trips_per_game", "td_rate",
             "Who finishes drives?", "Every offense inside the 20",
             "Red zone trips per game", "Trips that end in a touchdown",
             ["Rare but deadly", "Touchdown machines", "Stuck in the mud", "Kicker's best friend"], CREDIT, x_format="{x:.1f}")
    fourth_down_map("fourth_down", run(con, "fourth_down"))
    team_map("fourth_down_teams", run(con, "fourth_down_teams"), "Who goes for it on 4th?",
             "How often they go for it",
             {"anywhere": "All", "own_side": "Own 1-39", "midfield": "Midfield", "field_goal_range": "Opp. 40-21",
              "red_zone": "Red zone", "short_yardage": "1-2 to go"}, "{:.0%}", CREDIT)
    team_map("pass_defense", run(con, "pass_defense"), "Where can you throw on them?",
             "Yards allowed per pass by area",
             {"all_passes": "All", "behind_line": "Behind", "short": "0-9", "medium": "10-19", "deep": "20+",
              "left_side": "Left", "middle": "Middle", "right_side": "Right"}, "{:.1f}", CREDIT)

    # saved as a table so all the rookie queries can use it
    con.execute("CREATE TEMP TABLE player_snaps AS " + (QUERIES / "player_snaps.sql").read_text())
    team_map("rookie_teams", run(con, "rookie_teams"), "Who plays their rookies?",
             "Regulars = 25%+ of snaps. Got in = at least one",
             {"regulars": "Regulars", "got_in": "Got in", "all_snaps": "All snaps", "offense": "Offense",
              "defense": "Defense", "special_teams": "Special"}, "{:.0%}", ROOKIE_CREDIT)
    snap_lists("rookie_snaps", run(con, "rookie_snaps"))
    versus_average = run(con, "rookie_vs_average")
    rookie_bars("rookie_offense", versus_average, "Rookies vs. the average",
                {"qb_passing": "QB: passing yards", "rb_total": "RB: total yards",
                 "wr_receiving": "WR: receiving yards", "te_receiving": "TE: receiving yards"})
    rookie_bars("rookie_defense", versus_average, "Rookie defenders vs. average",
                {"dl_qb_hits": "Linemen: QB hits", "lb_tackles": "Linebackers: tackles",
                 "db_tackles": "Backs: tackles", "db_passes": "Backs: passes broken up"})
    quadrant("rookie_picks", run(con, "rookie_picks"), "draft_pick", "season_share",
             "Who was a steal?", "QB, RB, WR and TE rookies by snaps",
             "Draft pick", "Share of the offense's snaps this season",
             ["Worth the pick", "Late-round steals", "Still waiting", "Long shots"], ROOKIE_CREDIT, x_format="{x:.0f}")
    round_map("rookie_rounds", run(con, "rookie_rounds"))

    # Players
    quadrant("qb_blitz", run(con, "qb_blitz"), "calm_epa", "blitzed_epa",
             "Who beats the blitz?", "Points added per dropback",
             "Without a blitz", "When blitzed",
             ["Go ahead, blitz him", "Good luck", "Rough year", "Send the blitz"], FTN_CREDIT,
             x_format="{x:+.2f}", y_format="{x:+.2f}")
    quadrant("rb_carries", run(con, "rb_carries"), "carries_per_game", "epa_per_carry",
             "Who earns his carries?", "The 32 busiest running backs",
             "Carries per game", "Expected points added per carry",
             ["Give him the ball", "Workhorses", "Part-timers", "Too many carries"], CREDIT,
             x_format="{x:.0f}", y_format="{x:+.2f}")
    quadrant("kickers", run(con, "kickers"), "distance", "over_expected",
             "Who can you trust to kick?", "Field goals next to what an average kicker makes",
             "Average distance, in yards", "Field goals made above expected",
             ["Easy money", "Ice in his veins", "Shaky", "Asked to do too much"], CREDIT, x_format="{x:.0f}", y_format="{x:+.0%}")

    # Teams
    run_pass = run(con, "team_run_pass")
    quadrant("run_game", run_pass, "offense_run", "defense_run", "Who wins on the ground?", "Runs only",
             "Points added per run", "Points saved per run by the defense",
             ["Stops the run", "Owns the ground", "Loses both ways", "Runs it well"], CREDIT, x_format="{x:+.2f}", y_format="{x:+.2f}")
    quadrant("offense_style", run_pass, "offense_run", "offense_pass",
             "Run it or throw it?", "Points added per play on offense",
             "Runs", "Passes", ["Let him throw", "Pick your poison", "Send help", "Keep it on the ground"], CREDIT,
             x_format="{x:+.2f}", y_format="{x:+.2f}")
    quadrant("defense_style", run_pass, "defense_run", "defense_pass",
             "How do you beat them?", "Points saved per play on defense",
             "Against runs", "Against passes", ["Run on them", "Good luck", "However you want", "Throw on them"], CREDIT,
             x_format="{x:+.2f}", y_format="{x:+.2f}")
    quadrant("turnovers", run(con, "turnovers"), "giveaways", "takeaways",
             "Who wins the turnover battle?", "Turnovers per game",
             "Giveaways", "Takeaways", ["Ball hawks", "Chaos", "Quiet", "Butterfingers"], CREDIT,
             x_format="{x:.1f}", y_format="{x:.1f}")
    quadrant("big_plays", run(con, "big_plays"), "made", "allowed",
             "Who lives on big plays?", "Passes that gain 20+ yards",
             "Made by the offense", "Allowed by the defense",
             ["Always burned", "Track meet", "Nothing deep", "Big-play bullies"], CREDIT)
    # Results
    games = run(con, "team_games")
    season_map("season_map", games)
    teams = by_team(games)
    if teams:
        through = f"through Week {max(row['week'] for row in games)}"
        home_away, luck, spread = [], [], []
        for team, played in teams.items():
            margins = {side: [row["margin"] for row in played if row["home"] == side] for side in (0, 1)}
            if margins[0] and margins[1]:
                home_away.append({"team": team, "last_week": max(row["week"] for row in games),
                                  "home": sum(margins[1]) / len(margins[1]), "away": sum(margins[0]) / len(margins[0])})
            wins, losses, ties = [sum(check(row["margin"]) for row in played) for check in
                                  (lambda m: m > 0, lambda m: m < 0, lambda m: m == 0)]
            luck.append({"team": team, "last_week": max(row["week"] for row in games),
                         "margin": sum(row["margin"] for row in played) / len(played),
                         "win_rate": (wins + ties / 2) / len(played)})
            lines = [row["margin"] - row["expected"] for row in played if row["expected"] is not None]
            if lines:
                beat, short = sum(line > 0 for line in lines), sum(line < 0 for line in lines)
                spread.append({"team": team, "note": f"{beat}-{short}" + (f"-{len(lines) - beat - short}"
                                                                         if len(lines) > beat + short else ""),
                               "value": sum(lines) / len(lines)})
        quadrant("home_away", home_away, "away", "home",
                 "Who needs the home crowd?", "Average points won or lost by",
                 "On the road", "At home", ["Home bodies", "Good anywhere", "Bad anywhere", "Road warriors"], CREDIT,
                 x_format="{x:+.0f}", y_format="{x:+.0f}")
        quadrant("luck", luck, "margin", "win_rate",
                 "Lucky or good?", "Points won by and games won",
                 "Average points won or lost by", "Games won",
                 ["Lucky", "Really good", "Really bad", "Unlucky"], CREDIT, x_format="{x:+.0f}")
        above_below("expectations", spread, "Who beats expectations?",
                    f"Points better or worse than the betting line per game, {through}",
                    CREDIT + ". Win-loss = games better or worse than the line")

    # Fantasy. These tables are saved so all the queries below can use them
    con.execute("CREATE TEMP TABLE fantasy AS " + (QUERIES / "fantasy_points.sql").read_text())
    con.execute("CREATE TEMP TABLE defender_games AS " + (QUERIES / "defender_games.sql").read_text())
    catch = "a full point per catch"

    tackling = "Score: 1 per tackle, 2 per sack, tackle for loss or breakup, 4 per pick, -1 per miss"
    top_tens = run(con, "season_top_tens")
    for group, plural, score in [
            ("QB", "quarterbacks", None), ("RB", "running backs", None), ("WR", "receivers", None), ("TE", "tight ends", None),
            ("PR", "pass rushers", "Score: 1 per pressure, 2 if it's a sack"), ("LB", "linebackers", tackling),
            ("CB", "cornerbacks", "Score: 3 per interception, 1 per breakup, -2 per touchdown allowed"),
            ("S", "safeties", tackling)]:
        rows = [row for row in top_tens if row["position_group"] == group]
        week = rows[0]["last_week"] if rows else None
        bar_list(f"top_{group.lower()}", rows, f"The top 10 {plural}",
                 f"{'Defender score' if score else 'Fantasy points'} through Week {week}. Arrows = moves in 3 weeks",
                 f"{ROOKIE_CREDIT}\n{score}" if score else f"{CREDIT}. Scoring: {catch}", "{:.0f}" if score else "{:.1f}")

    swings = run(con, "fantasy_swing")
    for position, plural in [("QB", "quarterbacks"), ("RB", "running backs"), ("WR", "receivers"), ("TE", "tight ends"),
                             ("K", "kickers")]:
        rows = [row for row in swings if row["position"] == position]
        quadrant(f"{position.lower()}_swing", rows, "average", "swing",
                 f"Steady or streaky {plural}?", f"Fantasy points for the top {len(rows)}",
                 "Average points per game", "Normal swing up or down, in points",
                 ["Roll the dice", "Boom or bust stars", "Low and steady", "Start every week"], CREDIT,
                 x_format="{x:.0f}", y_format="{x:.0f}")

    allowed = run(con, "position_defense")
    for (image, group), title in zip(halves("position_defense", allowed), ["Who should you play against?", "Who should you avoid?"]):
        team_map(image, group, title, "Fantasy points allowed per game",
                 {"total": "All", "qb": "QB", "rb": "RB", "wr": "WR", "te": "TE"}, "{:.1f}",
                 CREDIT + f". Scoring: {catch}", everyone=allowed, size=26)
    opponents = run(con, "opponents")
    for position, plural in [("QB", "QBs"), ("RB", "RBs"), ("WR", "WRs"), ("TE", "TEs")]:
        schedule_map(f"{position.lower()}_opponents", [row for row in opponents if row["position"] == position],
                     position, plural)

    shares = run(con, "touch_shares")
    for kind, titles, subtitle in [
            ("rb", ["Who gets the carries?", "Who shares the carries?"], "Share of the team's carries for its top three backs"),
            ("wr", ["Which receivers get the ball?", "Which receivers share?"], "Share of the team's targets for its top three WRs"),
            ("te", ["Which tight ends get the ball?", "Which tight ends share?"], "Share of the team's targets for its top three TEs")]:
        share_bars(f"{kind}_shares", [row for row in shares if row["kind"] == kind], titles, subtitle, CREDIT)

    styles = run(con, "rb_style")
    quadrant("rb_targets", styles, "carries", "targets",
             "Runner or receiver?", "The 32 busiest running backs, per game",
             "Carries", "Targets", ["Pass catchers", "Do it all", "Part-timers", "Just hand it off"], CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("rb_contact", styles, "before_contact", "after_contact",
             "Who makes his own yards?", "Yards per carry before and after the first hit",
             "Before contact", "After contact", ["Does it himself", "Unstoppable", "Stuck", "Thank the line"], ROOKIE_CREDIT,
             x_format="{x:.1f}", y_format="{x:.1f}")

    # Defenders
    defenders = run(con, "defenders")

    def busiest(group, key, count=30):
        return sorted((row for row in defenders if row["position_group"] == group), key=lambda row: -row[key])[:count]
    rushers, linebackers = busiest("PR", "pressures"), busiest("LB", "tackles")
    quadrant("rush_sacks", rushers, "pressures", "sacks",
             "Who gets to the QB?", "The 30 pass rushers with the most pressures",
             "Pressures", "Sacks", ["Closers", "Game wreckers", "Quiet", "Almost there"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("rush_hits", rushers, "qb_hits", "tackles_for_loss",
             "Who lives in the backfield?", "The 30 pass rushers with the most pressures",
             "QB hits", "Tackles for loss", ["Run stoppers", "Everywhere", "Quiet", "QB hunters"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    corners = busiest("CB", "targets")
    quadrant("cb_breakups", corners, "targets", "broken_up",
             "Do you dare throw at him?", "The 30 most targeted cornerbacks",
             "Times targeted", "Passes broken up", ["Don't bother", "Bring it on", "Quiet", "Pick on him"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("cb_yards", corners, "targets", "yards_per_target",
             "Who gets burned?", "The 30 most targeted cornerbacks",
             "Times targeted", "Yards allowed per target",
             ["Beatable", "Burned a lot", "Locked down", "Busy and solid"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("lb_coverage", busiest("LB", "targets"), "targets", "yards_per_target",
             "Can he cover?", "The 30 linebackers thrown at the most",
             "Times targeted", "Yards allowed per target",
             ["Beatable", "Throw at him", "Locked down", "Busy and solid"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("lb_tackles", linebackers, "tackles", "missed_tackles",
             "Who wraps up?", "The 30 linebackers with the most tackles",
             "Tackles", "Missed tackles", ["Slips away", "Busy but leaky", "Few and safe", "Sure hands"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("cb_tackles", busiest("CB", "tackles"), "tackles", "missed_tackles",
             "Which cornerbacks can tackle?", "The 30 cornerbacks with the most tackles",
             "Tackles", "Missed tackles", ["Slips away", "Busy but leaky", "Few and safe", "Sure hands"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")

    safeties = busiest("S", "tackles")
    quadrant("s_ballhawks", busiest("S", "broken_up", 20), "broken_up", "interceptions",
             "Which safeties take the ball?", "The 20 safeties who broke up the most passes",
             "Passes broken up", "Interceptions", ["Steals it", "Ball hawks", "Quiet", "Knocks it down"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("s_tackles", safeties, "tackles", "missed_tackles",
             "The last line of defense", "The 30 safeties with the most tackles",
             "Tackles", "Missed tackles", ["Slips away", "Busy but leaky", "Few and safe", "Sure hands"], ROOKIE_CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")

    # Our predictions, added up. The three tables have the same columns, so they fit in one table
    con.execute("CREATE TEMP TABLE all_results (position, team, week, name, player_id, predicted, actual)")
    for position, rows in [("def", defenses), ("k", kickers), ("qb", quarterbacks)]:
        con.executemany("INSERT INTO all_results VALUES (?, ?, ?, ?, ?, ?, ?)",
                        [(position, row["team"], row["week"], row["team"] if position == "def" else row["name"],
                          row["team"] if position == "def" else row["name"], row["predicted"], row["actual"]) for row in rows])
    skill_results = run(con, "skill_results")
    con.executemany("INSERT INTO all_results VALUES (?, ?, ?, ?, ?, ?, ?)",
                    [(row["position"], row["team"], row["week"], row["name"], row["player_id"], row["predicted"], row["actual"])
                     for row in skill_results if row["place"] <= 30])      # the ones people start
    season = run(con, "season_results")
    ppr = CREDIT + f". Scoring: {catch}"
    for position, plural, count in [("rb", "Running backs", 30), ("wr", "Receivers", 30), ("te", "Tight ends", 20)]:
        results(f"{position}_results", [row for row in skill_results if row["position"] == position and row["place"] <= count],
                f"{plural}: hits and misses", ppr)
    order = {"qb": "Quarterbacks", "rb": "Running backs", "wr": "Receivers", "te": "Tight ends", "def": "Defenses", "k": "Kickers"}
    summary = {row["position"]: {**row, "name": order[row["position"]]} for row in run(con, "position_summary")}
    split_bars("summary", [summary[key] for key in order if key in summary], "How good are our predictions?",
               f"Every prediction, through Week {defenders[0]['last_week']}. RB, WR and TE: our top 30", ppr)
    booms = run(con, "boom_games")
    for position, plural in order.items():
        rows = [row for row in booms if row["position"] == position]
        if rows:
            bar_list(f"{position}_booms", rows, f"Boom {plural.lower()}",
                     f"Games far above our prediction, through Week {rows[0]['last_week']}",
                     CREDIT + ". Boom = at least 1.5 times our prediction, and 5 points more", "{:.0f}")
    for position, title, credit in [("def", "Defenses: the whole season", CREDIT), ("k", "Kickers: the whole season", switched),
                                    ("qb", "Quarterbacks: the whole season", CREDIT),
                                    ("rb", "Running backs: the whole season", ppr), ("wr", "Receivers: the whole season", ppr),
                                    ("te", "Tight ends: the whole season", ppr)]:
        results(f"{position}_season", [row for row in season if row["position"] == position], title, credit, season=True)

    busts = run(con, "bust_games")
    for position, plural in order.items():
        rows = [row for row in busts if row["position"] == position]
        if rows:
            bar_list(f"{position}_busts", rows, f"Bust {plural.lower()}",
                     f"Games far below our prediction, through Week {rows[0]['last_week']}",
                     CREDIT + ". Bust = at most half our prediction, and 5 points fewer", "{:.0f}")
    hits_map("top_10_hits", run(con, "top_10_hits"),
             {"qb": "QB", "rb": "RB", "wr": "WR", "te": "TE", "def": "DEF", "k": "K"}, ppr)

    # One player split two ways
    splits = run(con, "player_splits")
    for position, plural in [("QB", "quarterbacks"), ("RB", "running backs"), ("WR", "receivers"), ("TE", "tight ends"), ("DEF", "defenses")]:
        rows = [row for row in splits if row["position"] == position]
        key, points = position.lower(), f"Fantasy points per game for the top {len(rows)}"
        for image, x, y, title, x_title, y_title, corners in [
                ("halves", "early", "late", f"Which {plural} got better?", f"Weeks {2 if position == 'DEF' else 1} to 9", "Week 10 and later",
                 ["Late bloomers", "Great all year", "Quiet", "Cooled off"]),
                ("home", "home", "away", f"Which {plural} love home?", "At home", "Away",
                 ["Road warriors", "Great anywhere", "Quiet", "Homebodies"]),
                ("tough", "easy", "tough", "Who beats good offenses?" if position == "DEF" else f"Which {plural} beat the best?",
                 "Against everyone else", "Against top 10 " + ("quarterback teams" if position == "DEF" else "defenses"),
                 ["Rises up", "Never sit him" if position != "DEF" else "Always start", "Quiet", "Feasts on the weak"]),
                ("recent", "average", "recent", f"Which {plural} are hot?", "Whole season", "Last three weeks",
                 ["Heating up", "Hot all year", "Cold", "Cooling off"])]:
            quadrant(f"{key}_{image}", rows, x, y, title, points, x_title, y_title, corners,
                     CREDIT if position == "DEF" else ppr, x_format="{x:.0f}", y_format="{x:.0f}")
    starters = run(con, "top_12_weeks")
    for position, plural in [("QB", "quarterback"), ("RB", "running back"), ("WR", "receiver"), ("TE", "tight end")]:
        rows = [row for row in starters if row["position"] == position]
        bar_list(f"{position.lower()}_top_12", rows, f"The steadiest {plural}s",
                 f"Weeks as a top 12 {plural}, through Week {starters[0]['last_week']}" if rows else "", ppr, "{:.0f}")
    above_below("risers_fallers", run(con, "risers_fallers"), "Heating up, cooling off",
                "Points per game, last three weeks vs. before", ppr)

    # Yards, catches and touchdowns
    totals = run(con, "yards_touchdowns")
    for position, title in [("QB", "Which QBs find the end zone?"), ("RB", "Which backs find the end zone?"),
                            ("WR", "Which receivers score?"), ("TE", "Which tight ends score?")]:
        quadrant(f"{position.lower()}_yards", [row for row in totals if row["position"] == position], "yards", "tds",
                 title, "Passing and rushing totals" if position == "QB" else "Rushing and receiving totals", "Yards", "Touchdowns",
                 ["Scorers", "Does it all", "Quiet", "Due for touchdowns"], CREDIT, x_format="{x:,.0f}", y_format="{x:.0f}")
    catches = run(con, "catch_style")
    for position, plural in [("WR", "receivers"), ("TE", "tight ends")]:
        quadrant(f"{position.lower()}_catches", [row for row in catches if row["position"] == position],
                 "catch_distance", "after_catch", "Deep ball or catch and run?", f"The {plural} with the most catches",
                 "Catch distance, in yards past the line", "Yards after the catch",
                 ["Catch and run", "Does both", "Safe hands", "Deep threats"], CREDIT, x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("height_touchdowns", run(con, "height_touchdowns"), "height", "tds", "Do tall players score more?",
             "Height of the 30 players with the most TD catches", "Height, in inches", "Touchdown catches",
             ["Small and deadly", "Tall targets", "Short", "Tall"], CREDIT, x_format="{x:.0f}", y_format="{x:.0f}")

    # Teams
    quadrant("early_downs", run(con, "early_downs"), "pass_rate", "points_added", "Does passing early pay off?",
             "1st and 2nd down plays in close games", "How often they pass", "Points added per play",
             ["Running works", "Passing works", "Stuck running", "Passing fails"], CREDIT, y_format="{x:+.2f}")
    quadrant("takeaway_luck", run(con, "takeaway_luck"), "interceptions", "fumble_luck", "Good or lucky defense?",
             "Interceptions and loose balls", "Interceptions per game", "Share of opponents' fumbles recovered",
             ["Lucky bounces", "Good and lucky", "Nothing works", "Earned it"], CREDIT, x_format="{x:.1f}")

    for position, plural in [("WR", "receivers"), ("TE", "tight ends")]:
        rows = [row for row in run(con, "receiver_hands") if row["position"] == position]
        quadrant(f"{position.lower()}_drops", rows, "catch_rate", "drop_rate", "Who has the best hands?",
                 f"The {plural} with the most targets", "Share of targets caught", "Share of targets dropped",
                 ["Butterfingers", "Catches and drops", "Bad throws", "Sure hands"], ROOKIE_CREDIT)
        quadrant(f"{position.lower()}_air_yards", rows, "air_yards", "yards", "Who makes the most of it?",
                 f"The {plural} with the most targets", "Air yards thrown his way", "Receiving yards",
                 ["Makes his own", "Gets it all", "Quiet", "Due for more"], CREDIT, x_format="{x:,.0f}", y_format="{x:,.0f}")
    size = run(con, "size_and_play")
    # many quarterbacks are just as tall, so shift every other one a little to keep the badges apart
    passers = sorted((row for row in size if row["position"] == "QB"), key=lambda row: row["value"])
    passers = [{**row, "size": row["size"] + 0.4 * (i % 2)} for i, row in enumerate(passers)]
    quadrant("qb_height", passers, "size", "value", "Do tall QBs play better?",
             "Quarterbacks who play most weeks", "Height, in inches", "Points added per dropback",
             ["Short and good", "Tall and good", "Short", "Tall"], CREDIT, x_format="{x:.0f}", y_format="{x:+.2f}")
    quadrant("rb_weight", [row for row in size if row["position"] == "RB"], "size", "value", "Are big backs harder to stop?",
             "The 30 backs with the most carries", "Weight, in pounds", "Yards after contact per carry",
             ["Small and tough", "Bulldozers", "Small", "Big"], ROOKIE_CREDIT, x_format="{x:.0f}", y_format="{x:.1f}")
    quadrant("qb_running", run(con, "qb_running"), "yards", "tds", "Which QBs can run?", "Quarterbacks who play most weeks",
             "Rushing yards", "Rushing touchdowns", ["Sneaks it in", "Real runners", "Stays home", "Runs, rarely scores"], CREDIT,
             x_format="{x:.0f}", y_format="{x:.0f}")
    near = run(con, "red_zone_players")
    quadrant("qb_red_zone", [row for row in near if row["position"] == "QB"], "passes", "runs", "Pass or run near the goal?",
             "Quarterback plays inside the 20", "Passes", "Runs", ["Runs it in", "Does it all", "Rarely there", "Throws it in"],
             CREDIT, x_format="{x:.0f}", y_format="{x:.0f}")
    for position, title, what in [("RB", "Who gets the goal line work?", "carries"), ("WR", "Red zone receivers", "targets"),
                                  ("TE", "Red zone tight ends", "targets")]:
        rows = [row for row in near if row["position"] == position]
        bar_list(f"{position.lower()}_red_zone", rows, title,
                 f"Share of his team's {what} inside the 20, through Week {near[0]['last_week']}" if rows else "", CREDIT, "{:.0%}")
    movers = run(con, "first_downs")
    for group, title, what in [("RB", "Which backs move the chains?", "touch"), ("WR", "Which catchers move the chains?", "target")]:
        bar_list(f"{group.lower()}_first_downs", [row for row in movers if row["position_group"] == group], title,
                 f"First downs per {what}, through Week {movers[0]['last_week']}" if movers else "", CREDIT, "{:.0%}")

    # Records, 3rd downs and the ground game
    records = run(con, "team_records")
    for image, kind, title, subtitle in [
            ("close_games", "close", "Who wins the close ones?", "Wins minus losses in games decided by 8 points or fewer"),
            ("good_teams", "good", "Who beats good teams?", "Wins minus losses against teams with winning records")]:
        above_below(image, [{"team": row["team"], "value": row[f"{kind}_wins"] - row[f"{kind}_losses"],
                             "note": f"{row[f'{kind}_wins']}-{row[f'{kind}_losses']}"} for row in records], title, subtitle, CREDIT, "{:+.0f}")
    quadrant("fast_starts", records, "first_four", "since", "Did September tell the truth?", "Points won or lost by per game",
             "First four weeks", "Since then", ["Turned it around", "Good all along", "Bad all along", "Fell apart"], CREDIT,
             x_format="{x:+.0f}", y_format="{x:+.0f}")
    quadrant("schedule_difficulty", run(con, "schedule_difficulty"), "played", "left_to_play", "Who has it hard from here?",
             "How good the opponents are, in points per game", "Opponents so far", "Opponents left",
             ["Gets harder", "Hard all year", "Easy all year", "Gets easier"], CREDIT, x_format="{x:+.1f}", y_format="{x:+.0f}")
    quadrant("team_ages", run(con, "team_ages"), "age", "win_rate", "Do older teams win more?", "Average age of everyone who plays",
             "Average age, in years", "Games won", ["Young and good", "Old and good", "Young and learning", "Old and losing"],
             ROOKIE_CREDIT, x_format="{x:.1f}")
    downs = run(con, "third_downs")
    quadrant("third_downs", downs, "converted", "stopped", "Who owns 3rd down?", "3rd down runs and passes",
             "Offense gets the first down", "Defense stops them", ["Defense only", "Wins both", "Loses both", "Offense only"], CREDIT)
    bar_list("third_down_stops", [{**row, "name": row["team"], "note": f"{row['stops']} of {row['tries']}", "value": row["stopped"]}
                                  for row in downs[:10]], "Who gets off the field?",
             f"How often the defense stops a 3rd down, through Week {downs[0]['last_week']}" if downs else "", CREDIT, "{:.0%}")
    bar_list("third_down_distance", run(con, "third_down_distance"), "How hard is 3rd and long?",
             "How often the league gets the first down this season", CREDIT, "{:.0%}")
    directions = run(con, "run_directions")
    lanes = {"left_end": "Left\nend", "left_tackle": "Left\ntackle", "left_guard": "Left\nguard", "middle": "Middle",
             "right_guard": "Right\nguard", "right_tackle": "Right\ntackle", "right_end": "Right\nend", "average": "All"}
    for side, titles in [("offense", ["Where do the best run?", "Where do the rest run?"]),
                         ("defense", ["Where can you run on them?", "Who shuts down the run?"])]:
        rows = [row for row in directions if row["side"] == side]
        for (image, group), title in zip(halves(f"run_{side}", rows), titles):
            team_map(image, group, title, "Yards per carry" + (" allowed" if side == "defense" else ""), lanes, "{:.1f}", CREDIT,
                     everyone=rows, size=22)
    quarters = run(con, "quarters")
    for (image, group), title in zip(halves("quarters", quarters), ["When do the best score?", "When do the rest score?"]):
        team_map(image, group, title, "Points per game by quarter",
                 {f"{kind}_{n}": f"{word}\n{place}" for kind, word in [("scored", "Scored"), ("allowed", "Allowed")]
                  for n, place in enumerate(["1st", "2nd", "3rd", "4th"], start=1)}, "{:.1f}", CREDIT, everyone=quarters, size=22)

    # Rookies, week by week
    racers = run(con, "rookie_race")
    for position, plural in [("RB", "backs"), ("WR", "receivers"), ("TE", "tight ends")]:
        race(f"{position.lower()}_rookie_race", [row for row in racers if row["position"] == position], f"The race of the rookie {plural}",
             "Rushing and receiving yards, added up", "Yards so far", CREDIT)
    quadrant("rookie_values", run(con, "rookie_values"), "draft_pick", "points", "Which rookies paid off?",
             "Drafted rookies with the most fantasy points", "Draft pick", "Fantasy points this season",
             ["Worth the pick", "Late-round steals", "Still waiting", "Long shots"], ppr, x_format="{x:.0f}", y_format="{x:.0f}")
    quadrant("rookie_defenders", run(con, "rookie_defenders"), "sacks", "interceptions", "Rookies who take over",
             "Rookie defenders with the most sacks and picks", "Sacks", "Interceptions",
             ["Ball hawks", "Does it all", "Getting started", "QB hunters"], CREDIT, x_format="{x:.0f}", y_format="{x:.0f}")

    # Lists of ten with a team each. The numbers run through the newest week
    for name, title, subtitle, credit, number in [
            ("hard_to_predict", "Which teams fool us?", "Average miss of our predictions, in points", ppr, "{:.1f}"),
            ("red_zone_defense", "The best goal line defenses", "How often a red zone trip against them is a TD", CREDIT, "{:.0%}"),
            ("field_goal_tries", "Who keeps settling for 3?", "Field goal tries per game", CREDIT, "{:.1f}"),
            ("late_kicks", "Who has ice in his veins?", "Late kicks made to tie or win", CREDIT, "{:.0f}"),
            ("longest_kicks", "The longest kicks", "Field goals made, in yards", CREDIT, "{:.0f}"),
            ("broken_tackles", "Who won't go down?", "Tackles broken", ROOKIE_CREDIT, "{:.0f}"),
            ("clutch_qbs", "The clutch quarterbacks", "Points added in close 4th quarters", CREDIT, "{:.1f}"),
            ("rookie_classes", "The best rookie classes", "Fantasy points by a team's rookies", ppr, "{:.0f}")]:
        rows = run(con, name)
        bar_list(name, rows, title, f"{subtitle}, through Week {rows[0]['last_week']}" if rows else "", credit, number)

    # Awards. Every winner comes from a query above
    epa = run(con, "team_epa")
    passers = run(con, "qb_epa_depth")
    offense, defense = max(epa, key=lambda row: row["offense_epa"]), max(epa, key=lambda row: row["defense_epa"])
    if passers:
        scorers = {row["player_id"]: row for row in con.execute(
            "SELECT player_id, player, team, rookie, SUM(points) AS total FROM fantasy WHERE position <> 'K' GROUP BY player_id")}
        passer = max(passers, key=lambda row: row["epa_per_dropback"])
        scorer = max(scorers.values(), key=lambda row: row["total"])
        rookie = max((row for row in scorers.values() if row["rookie"]), key=lambda row: row["total"])
        rusher = max(rushers, key=lambda row: (row["sacks"], row["pressures"]))
        kicker = max(run(con, "kickers"), key=lambda row: row["over_expected"])
        steal = max((row for row in run(con, "rookie_picks") if row["draft_pick"] > 100), key=lambda row: row["season_share"])
        awards("season_awards", [
            ("Best offense", offense["team"], offense["team"], f"{offense['offense_epa']:+.2f} points added per play"),
            ("Best defense", defense["team"], defense["team"], f"{defense['defense_epa']:+.2f} points saved per play"),
            ("Best quarterback", passer["team"], passer["qb"], f"{passer['epa_per_dropback']:+.2f} points added per dropback"),
            ("Fantasy MVP", scorer["team"], scorer["player"], f"{scorer['total']:.1f} fantasy points"),
            ("Best fantasy rookie", rookie["team"], rookie["player"], f"{rookie['total']:.1f} fantasy points"),
            ("Best pass rusher", rusher["team"], rusher["player"], f"{rusher['sacks']:g} sacks, {rusher['pressures']} pressures"),
            ("Best kicker", kicker["team"], kicker["player"], f"{kicker['over_expected']:+.0%} field goals vs. expected"),
            ("Biggest steal", steal["team"], steal["player"],
             f"Pick {steal['draft_pick']}, played {steal['season_share']:.0%} of snaps")], defenders[0]["last_week"])

    # Games
    bar_list("comebacks", run(con, "comebacks"), "The biggest comebacks", "Most points down before winning, this season", CREDIT, "{:.0f}")
    # every defense's real points. Week 1 has no predictions, so it gets empty ones for def_results.sql
    con.execute("""INSERT INTO past_def_predictions (team, week, matchup) SELECT d.team, 1, '' FROM divisions d
                   WHERE NOT EXISTS (SELECT 1 FROM past_def_predictions WHERE week = 1)""")
    con.execute("CREATE TEMP TABLE def_scores AS " + (QUERIES / "def_results.sql").read_text())
    spots = run(con, "perfect_lineup")
    lineups = [[row for row in spots if row["week"] == week] for week in sorted({row["week"] for row in spots}, reverse=True)]
    lineup("perfect_lineup", lineups[0], "The perfect lineup", CREDIT + f". Scoring: {catch}")
    if len(lineups) >= 10:
        best = sorted(lineups, key=lambda rows: -sum(row["points"] for row in rows))[:10]
        stars = [max(rows, key=lambda row: row["points"]) for rows in best]
        bar_list("perfect_lineups", [{"team": star["team"], "name": f"Week {star['week']}", "last_week": star["last_week"],
                                      "note": f"{star['name'].split(' ', 1)[-1]}, {star['points']:.1f}", "value": sum(row["points"] for row in rows)}
                                     for star, rows in zip(stars, best)],
                 "The top 10 perfect lineups", f"Best possible points in a week, and its star, through Week {best[0][0]['last_week']}", CREDIT + f". Scoring: {catch}")
        for i, title in enumerate(["The best perfect lineup", "The second best lineup", "The third best lineup"], 1):
            lineup(f"perfect_lineup_{i}", best[i - 1], title, CREDIT + f". Scoring: {catch}")
    groups = defaultdict(list)
    for row in run(con, "team_lineups"):
        groups[row["team"]].append(row)
    ranking = sorted(({"team": team, "value": round(sum(row["points"] for row in rows), 1), "week": rows[0]["week"]} for team, rows in groups.items()), key=lambda row: (-row["value"], row["team"]))
    own = CREDIT + f". Scoring: {catch}"
    team_grid("team_fantasy", ranking, "Fantasy points by team", f"QB, 2 RB, 2 WR, TE, FLEX, K and DEF, Week {ranking[0]['week']}", own)
    for image, words, row in [("team_fantasy_best", "best", ranking[0]), ("team_fantasy_worst", "worst", ranking[-1])]:
        rows = groups[row["team"]]
        lineup(image, rows, f"The {words} team: {rows[0]['nick']}", own, f"The {rows[0]['nick']}' top scorer at every spot")
    margins = run(con, "division_points")
    division_table("division_points", margins, "Point differential by division", f"Points won or lost by this season, through Week {margins[0]['last_week']}", CREDIT)
    worst = run(con, "draft_help") if margins[0]["last_week"] >= 4 else []      # a few games say too little
    for i in range(1, 4 if worst else 1):
        rows = [row for row in worst if row["spot"] == i]
        draft_card(f"who_to_draft_{i}", rows, f"Who should the {rows[0]['nick']} draft?",
                   f"Fantasy points per game, {rows[0]['record']} through Week {rows[0]['last_week']}. Yellow = biggest need", own)
    ranked_weeks = run(con, "week_ranking")
    if len(ranked_weeks) >= 4:
        last, best, worst = ranked_weeks[0]["last_week"], ranked_weeks[0], ranked_weeks[-1]
        average = sum(row["value"] for row in ranked_weeks) / len(ranked_weeks)
        above_below("week_ranking_1", [{**row, "total": row["value"], "value": row["value"] - average, "note": f"Week {row['week']}: {row['value']:.1f}  ({row['star']} {row['star_points']:.1f})"} for row in ranked_weeks],
                    "Every week, ranked", f"Fantasy points per team vs. the average week ({average:.1f}), and the top scorer", own)
        spots = {"qb": "QB", "rb": "RB", "wr": "WR", "te": "TE", "k": "K", "def": "DEF"}
        week_map("week_ranking_2", ranked_weeks, "Where did the points come from?", f"Per team, best week on top. Yellow = most, through Week {last}", spots, own)
        above_below("week_ranking_3", [{"value": round(best[key], 1) - round(worst[key], 1), "last_week": last, "note": f"{spot}: {best[key]:.1f} vs. {worst[key]:.1f}"} for key, spot in spots.items()],
                    f"Why Week {best['week']} beat Week {worst['week']}", f"Points per team in the best and the worst week, through Week {last}", own)
    bar_list("biggest_games", run(con, "biggest_games"), "The biggest games", f"Fantasy points in one game, {catch}", CREDIT)
    bar_list("longest_plays", run(con, "longest_plays"), "The longest plays", "Yards gained, this season", CREDIT, "{:.0f}")
    bar_list("final_scores", run(con, "final_scores"), "The most common final scores", "Games since 1999", CREDIT, "{:.0f}")
    crews = run(con, "referees")
    if crews:
        bar_list("referees", crews, "Which referees throw flags?", f"The most penalties per game, through Week {max(row['last_week'] for row in crews)}", CREDIT)
    win_chance("win_chance", run(con, "win_chance"))
    super_bowls("super_bowls", run(con, "super_bowls"))
    facts = "Average points by both teams, since 1999"
    bar_list("temperature", run(con, "temperature"), "Does the cold stop points?", f"{facts}. Outdoor games", CREDIT)
    bar_list("kickoff_times", run(con, "kickoff_times"), "Do night games score more?", f"{facts}, by Eastern start time", CREDIT)
    bar_list("home_by_round", run(con, "home_by_round"), "Does home field matter?", "How often the home team wins, since 1999",
             CREDIT, "{:.1%}")

    bar_list("points_by_roof", run(con, "points_by_roof"), "Do roofs mean more points?", facts, CREDIT)
    bar_list("points_by_rest", run(con, "points_by_rest"), "Do short weeks hurt?", "Points a team scores by days of rest, since 1999", CREDIT)
    bar_list("stadiums", run(con, "stadiums"), "Where do the points happen?", facts, CREDIT)
    for name, title, subtitle in [("field_goal_distance", "How far is too far?", "Field goals made"),
                                  ("kick_months", "Do kickers freeze?", "Field goals made from 40 yards and farther")]:
        rows = run(con, name)
        bar_list(name, rows, title, f"{subtitle}, since {rows[0]['first_season']}" if rows else "", CREDIT, "{:.1%}")
    quadrant("kicks_indoors", run(con, "kicks_indoors"), "indoors", "outdoors", "Which kickers need a roof?",
             f"Field goals made since {con.execute('SELECT MIN(season) FROM kicks').fetchone()[0]}", "Under a roof", "Outside", ["Loves the wind", "Good anywhere", "Shaky", "Needs a roof"], CREDIT)

    # Fun
    bar_list("position_ages", run(con, "position_ages"), "Which positions stay young?", "Average age of the players on the field", ROOKIE_CREDIT)
    bar_list("first_names", run(con, "first_names"), "The best name in football", "Touchdowns scored this season, by first name", CREDIT, "{:.0f}")
    ages = run(con, "ages")
    for position, plural in [("QB", "quarterbacks"), ("RB", "running backs"), ("WR", "receivers"), ("TE", "tight ends")]:
        bar_list(f"{position.lower()}_ages", [row for row in ages if row["position"] == position], f"When do {plural} peak?",
                 f"Fantasy points per game by age, through Week {ages[0]['last_week']}" if ages else "", ppr)
    bar_list("colleges", run(con, "colleges"), "Which college wins fantasy?", "Fantasy points by former players this season", COLLEGE_CREDIT, "{:,.0f}")
    bar_list("jersey_numbers", run(con, "jersey_numbers"), "The luckiest jersey numbers", "Touchdowns scored this season, by number", CREDIT, "{:.0f}")
    bar_list("surprise_touchdowns", run(con, "surprise_touchdowns"), "Surprise touchdowns", "Scored by linemen and defenders this season", CREDIT, "{:.0f}")
    bar_list("rookie_colleges", run(con, "rookie_colleges"), "Which college is NFL ready?", "Rookie snaps on offense and defense this season", COLLEGE_CREDIT, "{:,.0f}")
    above_below("birthdays", run(con, "birthdays"), "Do birthdays bring luck?",
                "Fantasy points on his birthday, next to his average", CREDIT)

    # The combine. Bars show how far under 4.6 seconds a time is, so faster = longer
    fast = [{**row, "value": 4.6 - row["value"], "label": f"{row['value']:.2f}"} for row in run(con, "combine_forties")]
    bar_list("combine_forties", fast, "The fastest of the newest class", f"40 yard times at the {fast[0]['season']} combine. Longer bar = faster" if fast else "", COLLEGE_CREDIT)
    fast = [{**row, "value": 4.6 - row["value"], "label": f"{row['value']:.2f}"} for row in run(con, "fast_numbers")]
    bar_list("fast_numbers", fast, "The fastest jersey numbers", "Average 40 time at the combine. Longer bar = faster", ROOKIE_CREDIT)
    bar_list("speed_scores", run(con, "speed_scores"), "Big and fast, and then what?", "Best mix of weight and 40 time in the last ten classes", COLLEGE_CREDIT, "{:.0f}")
    above_below("fast_drafters", run(con, "fast_drafters"), "Who drafts for speed?",
                "Hundredths faster than others at the position, last ten drafts", ROOKIE_CREDIT)
    tests = run(con, "combine_and_play")
    for group, title, subtitle, x_title, y_title in [
            ("RB", "Do fast backs gain more?", "Rookie yards", "40 yard time", "Rookie yards"),
            ("WR", "Do fast receivers gain more?", "Rookie yards", "40 yard time", "Rookie yards"),
            ("TE", "Do fast tight ends gain more?", "Rookie yards", "40 yard time", "Rookie yards"),
            ("DB", "Do fast defenders pick off more?", "Interceptions", "40 yard time", "Interceptions so far"),
            ("PR", "Do big jumpers get more sacks?", "Sacks", "Broad jump in inches", "Sacks so far")]:
        rows = [row for row in tests if row["position_group"] == group]
        jump = group == "PR"
        quadrant(f"{group.lower()}_combine", rows, "test", "value", title,
                 f"{subtitle}, top {len(rows)} since the {rows[0]['first_season']} draft" if rows else "", x_title, y_title,
                 ["Skill beats tests", "Jumps and sacks", "", "Big jump, few sacks"] if jump else ["Fast and good", "Slow but good", "Only fast", ""],
                 ROOKIE_CREDIT, "{x:.0f}" if jump else "{x:.2f}", "{x:,.0f}")

    # The draft
    bar_list("first_round_qbs", run(con, "first_round_qbs"), "Do first-round QBs work out?", "Main starter for three seasons or more, since 2010", ROOKIE_CREDIT, "{:.0%}")
    bar_list("top_ten_picks", run(con, "top_ten_picks"), "How safe is a top ten pick?", "Made at least one Pro Bowl, drafted since 2010", ROOKIE_CREDIT, "{:.0%}")
    bar_list("pick_values", run(con, "pick_values"), "What is a draft pick worth?", "Average career value, drafted since 2010", ROOKIE_CREDIT)
    bar_list("defensive_stars", run(con, "defensive_stars"), "Where are defensive stars found?", "Share of defenders' Pro Bowls, drafted since 2010", ROOKIE_CREDIT, "{:.0%}")
    bar_list("sacks_by_round", run(con, "sacks_by_round"), "Where do sacks come from?", "Share of this season's sacks by draft round", CREDIT, "{:.0%}")
    bar_list("late_round_stars", run(con, "late_round_stars"), "The best late picks", "Most career value, rounds 5 to 7, last ten drafts", ROOKIE_CREDIT, "{:.0f}")
    above_below("draft_value", run(con, "draft_value"), "Who drafts the best?", "Career value per pick next to the same round, since 2016", ROOKIE_CREDIT)
    bar_list("drafted_kickers", run(con, "drafted_kickers"), "Is it worth drafting a kicker?", "Field goals made since 2010", CREDIT, "{:.1%}")
    rows = run(con, "rookie_yards_by_round")
    for position, plural in [("RB", "running backs"), ("WR", "receivers")]:
        bar_list(f"{position.lower()}_rookie_rounds", [row for row in rows if row["position"] == position], f"Do early {plural} pay off?",
                 "Average yards as a rookie, since 2010", CREDIT, "{:,.0f}")
    bar_list("te_years", run(con, "te_years"), "When do tight ends break out?", "Receiving yards per game by year in the league, since 2010", CREDIT)
    bar_list("rookie_points_history", run(con, "rookie_points_history"), "Which rookies help right away?", "Early picks with 10 fantasy points a game, since 2010", ppr, "{:.0%}")
    rows = run(con, "draft_colleges")
    bar_list("draft_colleges", rows, "Which college had the most picks?", f"Players taken in the {rows[0]['season']} draft" if rows else "", COLLEGE_CREDIT, "{:.0f}")
    rows = run(con, "draft_positions")
    team_map("draft_positions", rows, "What did every team draft?", f"Picks by position in the {rows[0]['season']} draft" if rows else "",
             {"total": "All", "qb": "QB", "rb": "RB", "wr": "WR", "te": "TE", "ol": "OL", "dl": "DL", "lb": "LB", "db": "DB"}, "{}", ROOKIE_CREDIT)

    rows = run(con, "redraft")
    bar_list("redraft", rows, f"If they redid the {rows[0]['season']} draft" if rows else "", "Rookies with the most fantasy points", ppr, "{:.0f}")

    quadrant("def_swing", run(con, "defense_swing"), "average", "swing", "Steady or streaky defenses?", "Fantasy points",
             "Average points per game", "Normal swing up or down, in points",
             ["Roll the dice", "Boom or bust stars", "Low and steady", "Start every week"], CREDIT, x_format="{x:.0f}", y_format="{x:.1f}")

    # Season to season
    rows = run(con, "three_seasons")
    for position, title, y_title in [("QB", "Three years of the best QBs", "Fantasy points per game"), ("RB", "Three years of the best backs", "Fantasy points per game"),
                                     ("WR", "Three years of the best receivers", "Fantasy points per game"), ("TE", "Three years of the best tight ends", "Fantasy points per game"),
                                     ("PR", "Three years of the sack leaders", "Sacks")]:
        race(f"{position.lower()}_three_seasons", [row for row in rows if row["position"] == position], title,
             f"{y_title}, top 4 this season who played all three", y_title, CREDIT if position == "PR" else ppr)
    changes = run(con, "season_changes")
    season = changes[0]["season"] if changes else 0
    better = ["Better", "Good twice", "Quiet twice", "Worse"]
    rough = ["Better", "Good twice", "Rough twice", "Worse"]
    for position, plural in [("QB", "quarterbacks"), ("RB", "running backs"), ("WR", "receivers"), ("TE", "tight ends"), ("DEF", "defenders")]:
        for image, flag, place, title in [("new_team", "moved", "moved_place", "New team, better season?"),
                                          ("second_year", "second_year", "second_place", "The second-year jump")]:
            rows = [row for row in changes if row["position"] == position and row[flag] and row[place] <= 20]
            if len(rows) >= 3:
                quadrant(f"{position.lower()}_{image}", rows, "before", "now", title,
                         "Defenders, points for tackles, sacks and picks" if position == "DEF" else f"{plural.capitalize()}, fantasy points per game", f"In {season - 1}", f"In {season}",
                         better, ppr if position != "DEF" else CREDIT, "{x:.0f}", "{x:.0f}")
    movers = sorted((row for row in changes if row["position"] in ("QB", "RB", "WR", "TE")), key=lambda row: row["value"])
    for name, rows, title, word in [("fantasy_risers", movers[::-1][:10], "Who made the biggest jump?", "gained"), ("fantasy_fallers", movers[:10], "Who fell the furthest?", "lost")]:
        bar_list(name, [{**row, "name": row["player"], "value": abs(row["value"]), "moved": 0, "note": f"{row['position']}, {row['before']:.1f} to {row['now']:.1f}"} for row in rows],
                 title, f"Fantasy points per game {word} since {season - 1}", ppr)
    quadrant("kicker_years", [row for row in changes if row["position"] == "K"], "before", "now", "Do good kickers stay good?", "Field goals made",
             f"In {season - 1}", f"In {season}", rough, CREDIT)
    quadrant("kicker_new_team", [row for row in changes if row["position"] == "K" and row["moved"]], "before", "now", "New team, better kicker?", "Field goals made",
             f"In {season - 1}", f"In {season}", rough, CREDIT)
    rows = run(con, "defense_years")
    quadrant("defense_years", rows, "before", "now", "Do good defenses stay good?", "Points allowed per game", f"In {rows[0]['season'] - 1}", f"In {rows[0]['season']}",
             ["Got worse", "Bad twice", "Good twice", "Got better"], CREDIT, "{x:.0f}", "{x:.0f}")

    # Power rankings and the rest of the team charts
    power = run(con, "power_rankings")
    if power and power[0]["last_week"] >= 4:      # after one week a team and its opponent cancel out
        through = f"through Week {power[0]['last_week']}"
        above_below("power_rankings", power, "Power rankings", f"Point margin plus opponent strength, {through}", CREDIT)
        climbers = sorted((row for row in power if row["moved"] and row["last_week"] >= 7), key=lambda row: -abs(row["moved"]))[:10]
        bar_list("power_movers", [{**row, "name": row["team"], "note": f"No. {row['place']} now, was {row['place'] + row['moved']}", "value": abs(row["moved"]), "label": " "} for row in climbers],
                 "Who is climbing, who is falling?", f"Places moved in the power rankings in three weeks, {through}", CREDIT, "{:.0f}")
    team_map("position_offense", run(con, "position_offense"), "Which offense feeds which position?", "Fantasy points per game",
             {"total": "All", "qb": "QB", "rb": "RB", "wr": "WR", "te": "TE"}, "{:.1f}", ppr)
    team_map("weak_spots", run(con, "weak_spots"), "Every defense's weak spot", "What it allows per game, yellow = weak",
             {"run_yards": "Run\nyards", "pass_yards": "Pass\nyards", "third_downs": "3rd down\n%", "big_plays": "Plays of\n20+", "touchdowns": "TDs"}, "{:.1f}", CREDIT)
    weeks = run(con, "season_weeks")
    bar_list("points_by_week", [{**row, "value": row["points"]} for row in weeks], "Do points dry up late in the year?", "Points per game, both teams, since 1999", CREDIT)
    bar_list("upsets_by_week", [{**row, "value": row["upsets"]} for row in weeks], "When do upsets happen?", "Games the underdog won, since 1999", CREDIT, "{:.0%}")
    above_below("division_margins", [{**row, "note": f"{row['division']}, {row['record']}"} for row in run(con, "division_margins")],
                "Which division is the best?", "Average point margin against other divisions this season", CREDIT)
    openers = sorted(run(con, "opening_plays"), key=lambda row: -row["value"])[:10]
    bar_list("opening_plays", [{**row, "name": row["team"]} for row in openers], "Who comes out throwing?", "First play of the game is a pass, this season", CREDIT, "{:.0%}")
    two_sides("opening_kick", run(con, "opening_kick"), "Take the ball or wait?", "How often each side wins this season", CREDIT)
    above_below("defense_ages", run(con, "defense_ages"), "Which defenses are old?", "Years older or younger than the average defense", ROOKIE_CREDIT)
    coaches = run(con, "new_coaches")
    if len(coaches) >= 3:
        season = coaches[0]["season"]
        quadrant("coach_wins", coaches, "wins_before", "wins_now", "Did the new coach help?", "Games won by teams with a new head coach",
                 f"In {season - 1}", f"In {season}", rough, CREDIT)
        quadrant("coach_defense", coaches, "allowed_before", "allowed_now", "Did the new coach fix the defense?", "Points allowed per game",
                 f"In {season - 1}", f"In {season}", ["Got worse", "Bad twice", "Good twice", "Got better"], CREDIT, "{x:.0f}", "{x:.0f}")
    bar_list("season_starts", run(con, "season_starts"), "How much does a good start matter?", "Made the playoffs after this start, since 1999", CREDIT, "{:.0%}")
    bar_list("drive_lengths", run(con, "drive_lengths"), "Do long drives pay off?", "Drives that ended in points this season", CREDIT, "{:.0%}")
    rows = run(con, "fourth_down_plays")
    bar_list("fourth_down_plays", rows, "The boldest 4th downs", f"Most yards needed and gained, through Week {rows[0]['last_week']}" if rows else "", CREDIT, "{:.0f}")
    lead_map("lead_win_rates", run(con, "lead_win_rates"))
    quadrant("week_1_scoring", run(con, "week_1_scoring"), "week_1", "since", "Did Week 1 tell the truth?", "Points per game", "Points in Week 1", "Average since",
             ["Slow start", "Real deal", "No points yet", "One-week wonder"], CREDIT, "{x:.0f}", "{x:.0f}")
    quadrant("rookie_debuts", run(con, "rookie_debuts"), "week_1", "since", "Did the rookie debut tell the truth?", "Fantasy points",
             "Points in Week 1", "Average since", ["Slow start", "Real deal", "Still quiet", "One-week wonder"], ppr, "{x:.0f}", "{x:.0f}")
    race("rookie_qb_race", run(con, "rookie_qb_race"), "The race of the rookie QBs", "Points added on pass plays (EPA)", "Points added so far", CREDIT)
    rows = run(con, "pass_rush_bars")
    bar_list("pass_rush_bars", rows, "Who bothers quarterbacks the most?", f"Pressures, through Week {rows[0]['last_week']}" if rows else "", ROOKIE_CREDIT, "{:.0f}")
    bar_list("kicker_ages", run(con, "kicker_ages"), "Do kickers get worse with age?", "Field goals made since 2010", CREDIT, "{:.1%}")
    bar_list("career_lengths", run(con, "career_lengths"), "Which positions last the longest?", "Average seasons, first to last, for 2005 to 2014 rookies", CREDIT)
    bar_list("last_names", run(con, "last_names"), "How many Smiths play in the NFL?", "Players with the same last name this season", CREDIT, "{:.0f}")
    bar_list("position_sizes", run(con, "position_sizes"), "How big are NFL players?", "Average weight in pounds and height", CREDIT, "{:.0f}")

    # Next season, once this one is almost over
    con.execute(f"CREATE TEMP TABLE season_predictions AS {(QUERIES / 'season_predictions.sql').read_text()}")
    ranked = by_position([dict(row) for row in con.execute("SELECT * FROM season_predictions ORDER BY position, place")])
    names = {"QB": "quarterbacks", "RB": "running backs", "WR": "receivers", "TE": "tight ends", "K": "kickers", "DEF": "defenses"}
    if games and max(row["week"] for row in games) >= 14 and ranked["QB"]:
        coming_season = ranked["QB"][0]["season"]
        guess = "Predicted fantasy points per game"
        for position, plural in names.items():
            bar_list(f"{position.lower()}_season_rankings", [{**row, "name": row["player"].split(".", 1)[-1], "note": f"{row['before']:.1f} in {coming_season - 1}"} for row in ranked[position][:10]],
                     f"The best {plural} of {coming_season}", guess + ". Early look", ppr if position != "DEF" else CREDIT)
        swings = by_position(run(con, "breakouts"))
        for position in ("QB", "RB", "WR", "TE"):
            young = [row for row in swings[position] if row["kind"] == "young"][:10]
            bar_list(f"{position.lower()}_breakouts", [{**row, "name": row["player"], "note": f"year {row['years'] + 1}, {row['before']:.1f} in {coming_season - 1}"} for row in young],
                     f"{coming_season} breakout {names[position]}", f"Predicted points per game, not a top {12 if position in ('QB', 'TE') else 24} {position} yet", ppr)
            falling = sorted((row for row in swings[position] if row["kind"] == "falling"), key=lambda row: row["change"])[:10]
            bar_list(f"{position.lower()}_fades", [{**row, "name": row["player"], "value": -row["change"], "note": f"{row['before']:.1f} to {row['value']:.1f} a game"} for row in falling],
                     f"{coming_season} bust risks: {names[position]}", "Biggest predicted drop in points per game", ppr, "-{:.1f}")
            rows = ranked[position]
            steps = [place for place in ((4, 8, 12, 16, 20, 24) if position in ("QB", "TE") else (6, 12, 18, 24, 30, 36, 42, 48)) if place <= len(rows)]
            bar_list(f"{position.lower()}_waiting", [{"name": f"No. {place}", "note": rows[place - 1]["player"], "value": 17 * (rows[0]["value"] - rows[place - 1]["value"])} for place in steps],
                     f"The cost of waiting on a {position}", f"Points lost over a season next to {rows[0]['player']}, predicted for {coming_season}", ppr, "{:.0f}")
        lucky = by_position(run(con, "lucky_units"))
        for position, what in [("DEF", "points added allowed (EPA)"), ("K", "field goal tries")]:
            for image, title, sign in [("breakouts", "Better than their points say", 1), ("fades", "Worse than their points say", -1)]:
                rows = sorted((row for row in lucky[position] if row["change"] * sign > 0), key=lambda row: -row["change"] * sign)[:10]
                bar_list(f"{position.lower()}_{image}", [{**row, "name": row["player"], "value": abs(row["change"]), "note": f"No. {row['fantasy']} in points, No. {row['lasting']} here"} for row in rows],
                         title, f"{names[position].capitalize()}: places apart in fantasy points and {what}", CREDIT, "{:.0f}")
        rows = run(con, "free_kickers")
        bar_list("free_kickers", [{key: value for key, value in row.items() if key != "team"} for row in rows], "Is the best kicker worth it?", "Fantasy points per game this season, 12-team league", CREDIT)
        cheat_sheet("cheat_sheet", {"QB": ranked["QB"][:20], "RB": ranked["RB"][:20], "WR": ranked["WR"][:20], "TE": ranked["TE"][:20]},
                    f"The {coming_season} cheat sheet", "Our season predictions, best on top. A full point per catch", CREDIT)
        cheat_sheet("cheat_sheet_flex", {"RB 21 to 40": ranked["RB"][20:40], "WR 21 to 40": ranked["WR"][20:40], "Defenses": ranked["DEF"][:20], "Kickers": ranked["K"][:20]},
                    f"The {coming_season} cheat sheet", "The next backs and receivers, defenses and kickers", CREDIT)

    # What teams need, and the draft that follows
    needs = run(con, "team_needs") if games and max(row["week"] for row in games) >= 4 else []      # one game says too little
    jobs = {"qb": "QB", "rb": "RB", "wr": "WR", "te": "TE", "line": "Line", "rush": "Pass\nrush", "run_defense": "Run\ndefense", "coverage": "Cover-\nage"}
    for half in ("AFC", "NFC"):
        rows = [row for row in needs if row["division"].startswith(half)]
        needs_map(f"team_needs_{half.lower()}", rows, jobs, f"What does every {half} team need?",
                  "Place in the league this season, yellow = biggest need", ppr)
    drafted = run(con, "new_picks")
    if drafted:
        picks = {(row["team"], row["job"]): row["picks"] for row in drafted}
        for half in ("AFC", "NFC"):
            needs_map(f"needs_and_picks_{half.lower()}", [row for row in needs if row["division"].startswith(half)], jobs, f"Did the {half} draft what it needed?",
                      f"{drafted[0]['season']} picks in rounds 1 to 4, yellow = biggest need", ROOKIE_CREDIT, picks)
        needs_map("defense_needs_and_picks", sorted(needs, key=lambda row: -row["rush"] - row["run_defense"] - row["coverage"]),
                  {"rush": "Pass rush\n(linemen)", "run_defense": "Run defense\n(linebackers)", "coverage": "Coverage\n(backs)"}, "Who fixed the defense?",
                  f"{drafted[0]['season']} picks in rounds 1 to 4, yellow = weak spot, weakest defense on top", ROOKIE_CREDIT, picks)
    rows = run(con, "rookie_predictions")
    if rows:
        bar_list("rookie_season_rankings", rows, f"The best rookies of {rows[0]['season']}", "Predicted points per game, from past picks at his spot", ROOKIE_CREDIT)
    rows = run(con, "rookie_qb_help")
    quadrant("rookie_qb_help", rows, "hit", "catchers", "What help do the rookie QBs get?", f"Drafted in {rows[0]['season']}, his team this season" if rows else "",
             "Dropbacks with a sack or hit", "Points a game by receivers and tight ends", ["Ready to win", "Good catchers, bad line", "Good line, few catchers", "On his own"], ppr, "{x:.0%}", "{x:.0f}")

    # This season next to the last one
    for name, title, subtitle in [("team_years", "Who got better, who got worse?", "Average point margin"), ("qb_years", "Which QBs got better?", "Points added per game (EPA)")]:
        rows = run(con, name)
        quadrant(name, rows, "before", "now", title, subtitle, f"In {rows[0]['season'] - 1}" if rows else "", f"In {rows[0]['season']}" if rows else "", better if name == "qb_years" else rough,
                 CREDIT, "{x:.0f}", "{x:.0f}")
    rows = run(con, "delay_of_game")
    rows = [{**row, "place": i, "top": rows[0]["value"], "note": f"{row['penalties']} in {row['games']} games"} for i, row in enumerate(rows, 1)]
    for i, title in enumerate(["Where does the clock run out?", "The ten stadiums in the middle", "Where is the clock no problem?"]):
        bar_list(f"delay_of_game_{i + 1}", rows[i * 10:i * 10 + 10], title, f"Delay of game penalties per game, both teams, through Week {rows[0]['last_week']}", CREDIT, "{:.2f}")
    bar_list("rare_plays", run(con, "rare_plays"), "The rarest plays of the season", "Times each one happened", CREDIT, "{:.0f}")
    if needs:
        cards = {row["team"]: dict(row) for row in needs}
        for row in run(con, "turnovers"):
            cards[row["team"]].update(row)
        for row in power:
            cards[row["team"]]["rating"] = row["value"]
        for team, card in cards.items():
            played = teams[team]
            card["wins"] = sum((row["margin"] > 0) + (row["margin"] == 0) / 2 for row in played) / len(played)
            card["scored"], card["allowed"] = (sum(row[key] for row in played) / len(played) for key in ("scored", "allowed"))
        stats = [("Games won", "wins", "{:.0%}", False), ("Points scored", "scored", "{:.1f}", False), ("Points allowed", "allowed", "{:.1f}", True), ("Power rating", "rating", "{:+.1f}", False),
                 ("QB play", "qb", "No. {}", True), ("RB points", "rb", "No. {}", True), ("WR points", "wr", "No. {}", True), ("TE points", "te", "No. {}", True), ("Protection", "line", "No. {}", True),
                 ("Pass rush", "rush", "No. {}", True), ("Run defense", "run_defense", "No. {}", True), ("Coverage", "coverage", "No. {}", True), ("Giveaways", "giveaways", "{:.1f}", True), ("Takeaways", "takeaways", "{:.1f}", False)]
        for division in sorted({card["division"] for card in cards.values()}):
            division_card(f"preview_{division.lower().replace(' ', '_')}", [card for card in cards.values() if card["division"] == division], list(cards.values()),
                          f"The {division}, side by side", f"Per game and league places, {needs[0]['season']} season. Yellow = near the top", stats, ppr)

    # After the season: who moved, and what they left behind
    moved = by_position(run(con, "new_teams"))
    if moved:
        old = moved["QB"][0]["season"]
        for position, plural in {**names, "DEF": "defenders"}.items():
            bar_list(f"{position.lower()}_on_new_teams", moved[position][:10], f"{plural.capitalize()} on new teams", f"{'Tackle, sack and pick' if position == 'DEF' else 'Fantasy'} points in {old}",
                     CREDIT if position in ("DEF", "K") else ppr, "{:.0f}")
        best = sorted((row for position in ("QB", "RB", "WR", "TE") for row in moved[position]), key=lambda row: -row["value"])[:10]
        bar_list("biggest_moves", best, "The biggest moves", f"Fantasy points in {old} by players with a new team", ppr, "{:.0f}")
        left = by_position(run(con, "left_behind"))
        for position, word in [("RB", "carries"), ("WR", "targets"), ("TE", "targets")]:
            bar_list(f"{position.lower()}_left_behind", left[position][:10], f"Whose {word} are up for grabs?", f"Share of {names[position].removesuffix('s')} {word} in {old} by players who left", CREDIT, "{:.0%}")

    # The coming schedule, once the league announces it
    schedule = run(con, "next_schedule")
    if schedule:
        year = schedule[0]["season"]
        rows = [{**row, "allowed": row["points"], "last_week": 0} for row in schedule]
        schedule_map("def_schedule", rows, "DEF", "defenses", f"Yellow = scored a lot in {year - 1}. {{}}")
        by_club = by_team(schedule)
        above_below("rest_days", [{"team": team, "value": sum(row["extra_rest"] for row in rows), "note": f"{sum(row['rest'] < 7 for row in rows)} short weeks"} for team, rows in by_club.items()],
                    "Who gets the most rest?", f"Days of rest next to the opponents, {year} schedule", CREDIT, "{:+.0f}")
        roofs = {team: sum(row["indoors"] for row in rows) for team, rows in by_club.items()}
        first = {row["team"]: row for row in reversed(ranked["K"])}      # one kicker per team
        best = sorted(first.values(), key=lambda row: (-roofs[row["team"]], row["place"]))[:10]
        bar_list("kicker_roofs", [{**row, "name": row["player"], "note": f"No. {row['place']} in our {year} rankings", "value": roofs[row["team"]]} for row in best],
                 "Which kickers play under a roof?", f"Games in a stadium with a roof, {year} schedule", CREDIT, "{:.0f}")
        week_1 = by_position(run(con, "week_1_predictions"))
        for position, plural in names.items():
            rankings(f"{position.lower()}_week_1", week_1[position], f"Week 1 {plural}", ppr if position != "DEF" else CREDIT)

    # The Super Bowl teams, once both are known
    stars = run(con, "super_bowl_stars")
    if stars:
        lines = [("Points a game", "points", "{:.1f}", False), ("Yards a game", "yards", "{:.0f}", False), ("Touchdowns", "tds", "{:.0f}", False), ("Best game", "best", "{:.1f}", False), ("Games", "games", "{:.0f}", False)]
        rush = [("Pressures", "pressures", "{:.0f}", False), ("Sacks", "sacks", "{:.1f}", False), ("QB hits", "hits", "{:.0f}", False), ("Games", "games", "{:.0f}", False)]
        for position, word in [("RB", "running back"), ("WR", "receiver"), ("TE", "tight end"), ("PR", "pass rusher")]:
            pair = [row for side in ("away", "home") for row in stars if row["position"] == position and row["side"] == side and row["place"] == 1]
            if len(pair) == 2:
                versus_card(f"super_bowl_{position.lower()}", *pair, "Super Bowl stars", f"The top {word} on each side. Green = better this season", rush if position == "PR" else lines, ROOKIE_CREDIT if position == "PR" else ppr)
        bar_list("super_bowl_colleges", run(con, "super_bowl_colleges"), "Super Bowl colleges", "Players on the two teams who played this season", COLLEGE_CREDIT, "{:.0f}")

    # Cards for the coming game of the week and the coming Monday night game. If there are two on Monday, the better one
    coming = [row for row in run(con, "game_of_week") if row["home_score"] is None]
    best = [row for row in coming if row["rank"] == 1][:1]
    monday = [row for row in coming if row["week"] == coming[0]["week"] and date.fromisoformat(row["gameday"]).weekday() == 0][:1]
    picks = [(game, "team_card", "Game of the week", "qb_card", "QB head to head") for game in best]
    picks += [(game, "monday_card", "Monday night matchup", "monday_qb_card", "Monday night QBs") for game in monday]
    for game, team_image, team_title, qb_image, qb_title in picks if games else []:
        when = {"REG": f"Week {game['week']}", "WC": "Wild card round", "DIV": "Divisional round",
                "CON": "Conference title game", "SB": "Super Bowl"}[game["game_type"]]
        sources = [run_pass, run(con, "turnovers"), run(con, "red_zone")]
        sides, passers = [], []
        qb_stats = run(con, "qb_card")
        for side in ("away", "home"):
            team = game[f"{side}_team"]
            card = {"name": team}
            for rows in sources:
                card.update(next(row for row in rows if row["team"] == team))
            played = teams[team]
            card["scored"] = sum(row["scored"] for row in played) / len(played)
            card["allowed"] = sum(row["allowed"] for row in played) / len(played)
            card["wins"] = sum((row["margin"] > 0) + (row["margin"] == 0) / 2 for row in played) / len(played)
            sides.append(card)
            starters = ([row for row in qb_stats if row["player_id"] == game[f"{side}_qb_id"]]
                        or sorted((row for row in qb_stats if row["team"] == team), key=lambda row: -row["season_points"]))
            passers += [{**row, "team": team, "name": row["player"]} for row in starters[:1]]
        versus_card(team_image, *sides, team_title, f"{when}: {sides[0]['team']} at {sides[1]['team']}. "
                    "Green = better this season", [
                        ("Games won", "wins", "{:.0%}", False), ("Points scored", "scored", "{:.1f}", False),
                        ("Points allowed", "allowed", "{:.1f}", True), ("Points added per pass", "offense_pass", "{:+.2f}", False),
                        ("Points added per run", "offense_run", "{:+.2f}", False), ("Points saved per pass", "defense_pass", "{:+.2f}", False),
                        ("Points saved per run", "defense_run", "{:+.2f}", False), ("Red zone TDs", "td_rate", "{:.0%}", False),
                        ("Giveaways", "giveaways", "{:.1f}", True), ("Takeaways", "takeaways", "{:.1f}", False)], CREDIT)
        if len(passers) == 2:
            versus_card(qb_image, *passers, qb_title, f"{when}: {game['away_team']} at {game['home_team']}. "
                        "Green = better this season", [
                            ("Fantasy points a game", "fantasy", "{:.1f}", False), ("Passing yards a game", "yards", "{:.0f}", False),
                            ("Touchdown passes", "tds", "{}", False), ("Interceptions", "interceptions", "{}", True),
                            ("Points added per play", "epa", "{:+.2f}", False), ("Accuracy vs. expected", "cpoe", "{:+.1%}", False),
                            ("Sacked", "sack_rate", "{:.1%}", True), ("Rushing yards a game", "rush_yards", "{:.0f}", False)], CREDIT)
    con.close()
