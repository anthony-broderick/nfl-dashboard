"""Draws the Data Insights images from nfl.db, sized for an Instagram post (1080 x 1350)."""
import sqlite3
from pathlib import Path

import matplotlib
matplotlib.use("Agg")       # draw straight to files, no window needed
import matplotlib.pyplot as plt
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
LOGO = 46      # pixels, small enough to leave room for the names
CREDIT = "Data: nflverse"
FTN_CREDIT = "Data: nflverse and FTN Data (CC BY-SA 4.0)"
SLEEPER_CREDIT = "Data: nflverse and Sleeper. Both use the same scoring"
ROOKIE_CREDIT = "Data: nflverse and Pro Football Reference"
NGS_CREDIT = "Data: nflverse and NFL Next Gen Stats"

HEADING = font_manager.FontProperties(fname=ASSETS / "fonts" / "CabinSketch-Bold.ttf")
TEXT = font_manager.FontProperties(fname=ASSETS / "fonts" / "Schoolbell-Regular.ttf")
LINE = {"lw": 4, "marker": "o", "ms": 11, "mec": DARK, "mew": 2}
HEAT = LinearSegmentedColormap.from_list("heat", ["#1f4a70", "#6f8f8c", YELLOW])      # low to high
LOGOS = {file.stem: plt.imread(file) for file in (ASSETS / "logos").glob("*.png")}


# =======================================
# Getting the numbers
# =======================================
def run(con, name):
    """Runs a query file and returns its rows as dictionaries."""
    return [dict(row) for row in con.execute((QUERIES / f"{name}.sql").read_text())]


def predict_past_weeks(con):
    """Fills past_def_predictions, past_k_predictions and past_qb_predictions with what we'd have predicted each week.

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
        for position in ["def", "k", "qb"]:
            cursor = past.execute((QUERIES / f"{position}_predictions.sql").read_text())
            columns = [col[0] for col in cursor.description]
            if i == 0:
                con.execute(f"CREATE TEMP TABLE past_{position}_predictions ({', '.join(columns)})")
            con.executemany(
                f"INSERT INTO past_{position}_predictions VALUES ({','.join('?' * len(columns))})", cursor)
    past.close()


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


def add_logo(ax, team, x, y, size):
    """Puts a team logo on a white circle, so dark logos show up on the blue."""
    ax.plot(x, y, "o", ms=size * 0.72, color=WHITE, mec=BLUE, mew=1.5, zorder=3, clip_on=False)
    picture = OffsetImage(LOGOS[team], zoom=size * 0.6 / 300, resample=True)
    ax.add_artist(AnnotationBbox(picture, (x, y), frameon=False, zorder=3, annotation_clip=False))


def style_axes(ax, x_title, y_title):
    ax.set_xlabel(x_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.set_ylabel(y_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.tick_params(colors=WHITE, length=0, pad=8)
    for tick in ax.get_xticklabels() + ax.get_yticklabels():
        tick.set(fontproperties=TEXT, fontsize=18)
    ax.spines[:].set_visible(False)


def quadrant(name, rows, x, y, title, subtitle, x_title, y_title, corners, credit,
             x_format="{x:.0%}", y_format="{x:.0%}"):
    """A scatter plot of logos split into four by the average lines.

    corners = what the top left, top right, bottom left and bottom right mean.
    """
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

    for row in rows:
        add_logo(ax, row["team"], row[x], row[y], LOGO)
    # last names for players, team codes for teams
    add_names(fig, ax, [((row.get("qb") or row.get("player") or row["team"]).split(".", 1)[-1], row[x], row[y])
                       for row in rows])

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
            level = min(max((value - low) / (high - low), 0), 1)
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


def team_map(name, rows, title, subtitle, columns, number, credit):
    """One row per team. Each column has its own color scale, so its highest number is the brightest."""
    if not rows:
        return
    fig = new_image(title, f"{subtitle}, through Week {max(row['last_week'] for row in rows)}", credit)
    ax = fig.add_axes([0.16, 0.05, 0.78, 0.775])
    levels, texts = [], []
    for row in rows:
        levels.append([])
        texts.append([])
        for key in columns:
            values = [other[key] for other in rows if other[key] is not None]
            missing = row[key] is None
            levels[-1].append(None if missing else (row[key] - min(values)) / ((max(values) - min(values)) or 1))
            texts[-1].append("" if missing else number.format(row[key]))
    heat_map(ax, levels, texts, 0, 1, 17)
    heat_labels(ax, columns.values(), [row["team"] for row in rows], 18)
    ax.xaxis.tick_top()
    ax.tick_params(axis="y", pad=44)
    for i, row in enumerate(rows):
        add_logo(ax, row["team"], -0.045 * len(columns), i + 0.5, 36)
    save(fig, name)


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
        add_logo(ax, throws[0]["team"], 0.24, -0.45, 40)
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
            add_logo(ax, row["team"], left + 36, middle, 48)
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
            add_logo(ax, row["team"], longest * 0.065, i + 0.5, 44)
            for x, text, side in [(0.135, row["player"], "left"), (1.17, f"{row['value']:.1f}", "right")]:
                ax.text(longest * x, i + 0.52, text, fontproperties=TEXT, fontsize=21, color=WHITE, ha=side, va="center",
                        zorder=5, path_effects=[withStroke(linewidth=4, foreground=DARK)])
        ax.axvline(average, color=WHITE, ls="--", lw=3, zorder=4)
    save(fig, name)


def sleeper_table(name, rows, title):
    """Last week's predictions from us and Sleeper, with the closer one in green."""
    if not rows:
        return
    rows = [row for row in rows if row["week"] == rows[0]["week"]]      # newest week only
    us = sum(row["our_miss"] < row["sleeper_miss"] for row in rows)
    them = sum(row["our_miss"] > row["sleeper_miss"] for row in rows)
    fig = new_image(title, f"Week {rows[0]['week']} predictions. Green was closer to the real points", SLEEPER_CREDIT)
    ax = fig.add_axes([0, 0.055, 1, 0.8])
    ax.set(xlim=(0, 1080), ylim=(1080, 0))
    ax.axis("off")
    half = (len(rows) + 1) // 2
    decimals = decimals_needed(rows)
    step = min(900 / half, 62)

    for left, group in [(40, rows[:half]), (555, rows[half:])]:
        for offset, column in [(296, "Us"), (383, "Sleeper"), (470, "Actual")]:
            ax.text(left + offset, 34, column, fontproperties=TEXT, fontsize=18, color=WHITE, ha="right", va="center")
        for i, row in enumerate(group):
            middle = 60 + step * (i + 0.5)
            ax.add_patch(Rectangle((left, middle - step / 2 + 2), 485, step - 4, color=DARK))
            add_logo(ax, row["team"], left + 32, middle, min(step * 0.92, 46))
            ax.text(left + 62, middle, row["name"], fontproperties=TEXT, fontsize=19, color=WHITE, va="center")
            for offset, key, closer in [(300, "ours", row["our_miss"] < row["sleeper_miss"]),
                                        (386, "sleeper", row["our_miss"] > row["sleeper_miss"])]:
                if closer:
                    ax.add_patch(Rectangle((left + offset - 70, middle - step / 2 + 7), 76, step - 14, color=GREEN))
                ax.text(left + offset - 4, middle, f"{row[key]:.1f}", fontproperties=TEXT, fontsize=21, color=WHITE,
                        ha="right", va="center")
            ax.text(left + 468, middle, f"{row['actual']:.{decimals}f}", fontproperties=TEXT, fontsize=21, color=WHITE,
                    ha="right", va="center")

    ax.add_patch(Rectangle((40, 1000), 1000, 68, facecolor="none", edgecolor=WHITE, lw=2, ls="--"))
    ax.text(64, 1034, "Who was closer?", fontproperties=HEADING, fontsize=30, color=YELLOW, va="center")
    ax.text(1016, 1034, f"Us {us}, Sleeper {them}, tied {len(rows) - us - them}", fontproperties=TEXT, fontsize=25,
            color=WHITE, ha="right", va="center")
    save(fig, name)


def sleeper_season(name, rows):
    """How far off we and Sleeper were each week, on average."""
    if not rows:
        return
    fig = new_image("Us vs. Sleeper", "How many points each prediction was off. Lower is better", SLEEPER_CREDIT)
    for bottom, position, heading in [(0.635, "DEF", "Defenses"), (0.37, "K", "Kickers"),
                                      (0.105, "QB", "Quarterbacks")]:
        group = [row for row in rows if row["position"] == position]
        weeks = sorted({row["week"] for row in group})
        ax = fig.add_axes([0.13, bottom, 0.81, 0.2], facecolor=DARK)
        shown = []
        for key, label, color, dashes in [("sleeper_miss", "Sleeper", WHITE, "-"), ("our_miss", "Us", YELLOW, "--")]:
            values = [average([row[key] for row in group if row["week"] == week]) for week in weeks]
            season = average([row[key] for row in group])
            ax.plot(weeks, values, dashes, color=color, label=f"{label} ({season:.2f} for the season)", **LINE)
            shown += values
        week_axes(ax, shown, "Average miss")
        ax.set_title(heading, fontproperties=HEADING, fontsize=26, color=YELLOW, loc="left", pad=6)
        if position != "QB":
            ax.set_xlabel("")
    save(fig, name)


def average(values):
    return sum(values) / len(values)


def decimals_needed(rows):
    """Quarterbacks score fractions of a point; defenses and kickers don't."""
    return 1 if any(row["actual"] % 1 for row in rows) else 0


def add_names(fig, ax, points):
    """Writes each name beside its logo, on whichever side is the least crowded."""
    radius = LOGO / 2
    spots = [ax.transData.transform((x, y)) for _, x, y in points]
    taken = [(px - radius, py - radius, px + radius, py + radius) for px, py in spots]
    left, bottom, right, top = ax.get_window_extent().extents

    def crowding(box):
        overlap = sum(max(0, min(box[2], b[2]) - max(box[0], b[0])) * max(0, min(box[3], b[3]) - max(box[1], b[1]))
                      for b in taken)
        outside = box[0] < left or box[2] > right or box[1] < bottom or box[3] > top
        return overlap + 10000 * outside

    for (name, _, _), (px, py) in zip(points, spots):
        label = fig.text(0, 0, name, fontproperties=TEXT, fontsize=17, color=WHITE, zorder=5,
                         path_effects=[withStroke(linewidth=4, foreground=DARK)])
        size = label.get_window_extent()
        w, h = size.width, size.height
        choices = [(px - w / 2, py - radius - h), (px - w / 2, py + radius),
                   (px + radius + 3, py - h / 2), (px - radius - 3 - w, py - h / 2),
                   (px + radius * 0.7, py - radius - h * 0.7), (px - radius * 0.7 - w, py - radius - h * 0.7),
                   (px + radius * 0.7, py + radius * 0.7), (px - radius * 0.7 - w, py + radius * 0.7)]
        x, y = min(choices, key=lambda c: crowding((c[0], c[1], c[0] + w, c[1] + h)))
        taken.append((x, y, x + w, y + h))
        label.set_position(fig.transFigure.inverted().transform((x, y)))
        label.set_verticalalignment("bottom")


def results(name, rows, title, credit):
    """Three lists side by side: who beat our prediction, who was close, and who fell short."""
    if not rows:
        return
    rows = [row for row in rows if row["week"] == rows[0]["week"]]      # newest week only
    miss = sum(abs(row["difference"]) for row in rows) / len(rows)
    over = [row for row in rows if row["difference"] > CLOSE]
    close = [row for row in rows if abs(row["difference"]) <= CLOSE]
    under = [row for row in rows if row["difference"] < -CLOSE][::-1]      # biggest miss first
    fig = new_image(title, f"Week {rows[0]['week']} predicted vs. real points. {len(close)} of {len(rows)} were within "
                           f"{CLOSE}, average miss {miss:.1f}", credit)
    ax = fig.add_axes([0, 0.055, 1, 0.8])
    ax.set(xlim=(0, 1080), ylim=(1080, 0))
    ax.axis("off")
    decimals = decimals_needed(rows)
    step = min(890 / max(len(over), len(close), len(under)), 62)

    for left, heading, group, color in [(30, "Overperformed", over, GREEN), (375, f"Within {CLOSE} points", close, AMBER),
                                        (720, "Underperformed", under, RED)]:
        ax.text(left + 4, 22, heading, fontproperties=HEADING, fontsize=26, color=YELLOW, va="center")
        for offset, column in [(203, "Pred."), (257, "Actual"), (318, "+/-")]:
            ax.text(left + offset, 66, column, fontproperties=TEXT, fontsize=13, color=WHITE, ha="right", va="center")
        for i, row in enumerate(group):
            middle = 88 + step * (i + 0.5)
            ax.add_patch(Rectangle((left, middle - step / 2 + 2), 330, step - 4, color=DARK))
            add_logo(ax, row["team"], left + 24, middle, min(step * 0.88, 40))
            ax.text(left + 50, middle, row["name"], fontproperties=TEXT, fontsize=16, color=WHITE, va="center")
            ax.add_patch(Rectangle((left + 262, middle - step / 2 + 7), 62, step - 14, color=color))
            for offset, value in [(203, f"{row['predicted']:.1f}"), (256, f"{row['actual']:.{decimals}f}"),
                                  (319, f"{row['difference']:+.1f}")]:
                ax.text(left + offset, middle, value, fontproperties=TEXT, fontsize=18, color=WHITE,
                        ha="right", va="center")

    predicted, actual = sum(row["predicted"] for row in rows), sum(row["actual"] for row in rows)
    ax.add_patch(Rectangle((40, 1000), 1000, 68, facecolor="none", edgecolor=WHITE, lw=2, ls="--"))
    ax.text(64, 1034, "Total", fontproperties=HEADING, fontsize=30, color=YELLOW, va="center")
    for x, text in [(400, f"Predicted {predicted:.1f}"), (670, f"Actual {actual:.{decimals}f}"),
                    (1016, f"Difference {actual - predicted:+.1f}")]:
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


# =======================================
# One image per question
# =======================================
if __name__ == "__main__":
    con = sqlite3.connect(FOLDER / "nfl.db")
    con.row_factory = sqlite3.Row
    predict_past_weeks(con)

    switched = CREDIT + ". Teams that switched kickers are left out"
    for name in ["def_results", "k_results", "qb_results"]:      # saved as tables so vs_sleeper.sql can use them
        con.execute(f"CREATE TEMP TABLE {name} AS " + (QUERIES / f"{name}.sql").read_text())
    defenses, kickers, quarterbacks = [[dict(row) for row in con.execute(f"SELECT * FROM {name}")]
                                       for name in ["def_results", "k_results", "qb_results"]]
    results("def_results", defenses, "Defenses: hits and misses", CREDIT)
    results("k_results", kickers, "Kickers: hits and misses", switched)
    results("qb_results", quarterbacks, "Quarterbacks: hits and misses", CREDIT)
    weekly_totals("def_weekly", defenses, "Defenses, week by week", CREDIT)
    weekly_totals("k_weekly", kickers, "Kickers, week by week", switched)
    weekly_totals("qb_weekly", quarterbacks, "Quarterbacks, week by week", CREDIT)

    if con.execute("SELECT 1 FROM sqlite_master WHERE name = 'sleeper_projections'").fetchone():
        versus = run(con, "vs_sleeper")
        sleeper_season("vs_sleeper", versus)
        sleeper_table("def_vs_sleeper", [row for row in versus if row["position"] == "DEF"], "Defenses: us vs. Sleeper")
        sleeper_table("k_vs_sleeper", [row for row in versus if row["position"] == "K"], "Kickers: us vs. Sleeper")
        sleeper_table("qb_vs_sleeper", [row for row in versus if row["position"] == "QB"],
                      "Quarterbacks: us vs. Sleeper")

    # 14 dropbacks a week is the NFL's own cutoff for its passing leaders
    qbs = run(con, "qb_hit_rate")
    qbs = [row for row in qbs if row["dropbacks"] >= 14 * max(q["last_week"] for q in qbs)]
    quadrant("qb_hits", qbs, "hit_rate_not_blitzed", "hit_rate_blitzed",
             "Who gets hit the most?", "How often each QB is sacked or hit",
             "Without a blitz", "When blitzed",
             ["Blitz bothers him", "Always under fire", "Well protected", "Better vs the blitz"],
             FTN_CREDIT)
    quadrant("qb_epa", run(con, "qb_epa_aggressiveness"), "aggressiveness", "epa_per_dropback",
             "Does playing risky pay off?", "Tight-window throws and points added per play",
             "Passes thrown into tight coverage", "Expected points added per dropback",
             ["Safe and good", "Risky and good", "Safe but struggling", "Risky and struggling"],
             NGS_CREDIT, y_format="{x:+.2f}")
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
    con.close()
