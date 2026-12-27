"""Draws the Data Insights images from nfl.db, sized for an Instagram post (1080 x 1350)."""
import sqlite3
from pathlib import Path

import matplotlib
matplotlib.use("Agg")       # draw straight to files, no window needed
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.offsetbox import AnnotationBbox, OffsetImage
from matplotlib.patches import Rectangle
from matplotlib.patheffects import withStroke

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
QUERIES = FOLDER / "Queries"
ASSETS = FOLDER / "Assets"
IMAGES = FOLDER / "Images"
BLUE, DARK, WHITE = "#3b7bb0", "#2b6190", "#ffffff"      # same blue as the website
YELLOW, GREEN, RED = "#ffe27a", "#1f7a45", "#b83232"
LOGO = 46      # pixels, small enough to leave room for the names
CREDIT = "Data: nflverse"
FTN_CREDIT = "Data: nflverse and FTN Data (CC BY-SA 4.0)"
NGS_CREDIT = "Data: nflverse and NFL Next Gen Stats"

HEADING = font_manager.FontProperties(fname=ASSETS / "fonts" / "CabinSketch-Bold.ttf")
TEXT = font_manager.FontProperties(fname=ASSETS / "fonts" / "Schoolbell-Regular.ttf")
LOGOS = {file.stem: plt.imread(file) for file in (ASSETS / "logos").glob("*.png")}


# =======================================
# Getting the numbers
# =======================================
def run(con, name):
    """Runs a query file and returns its rows as dictionaries."""
    con.row_factory = sqlite3.Row
    return [dict(row) for row in con.execute((QUERIES / f"{name}.sql").read_text())]


def predict_last_week(con):
    """Fills last_week_def and last_week_k with what we'd have predicted before last week.

    It hides last week's scores in a copy of the database, so the prediction
    queries think that week is still coming up. nfl.db itself isn't changed.
    """
    season, week = con.execute("""
        SELECT season, MAX(week) FROM (
            SELECT season, week FROM games
            WHERE game_type = 'REG' AND season = (SELECT MAX(season) FROM games)
            GROUP BY season, week
            HAVING COUNT(home_score) = COUNT(*)      -- every game is finished
        )""").fetchone()
    if week is None:
        raise SystemExit("No finished week yet, so there is nothing to draw")

    past = sqlite3.connect(":memory:")
    con.backup(past)
    past.execute("UPDATE games SET home_score = NULL, away_score = NULL WHERE season = ? AND week >= ?",
                 (season, week))
    for position in ["def", "k"]:
        cursor = past.execute((QUERIES / f"{position}_predictions.sql").read_text())
        columns = [col[0] for col in cursor.description]
        con.execute(f"CREATE TEMP TABLE last_week_{position} ({', '.join(columns)})")
        con.executemany(f"INSERT INTO last_week_{position} VALUES ({','.join('?' * len(columns))})", cursor)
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
    ax.add_artist(AnnotationBbox(picture, (x, y), frameon=False, zorder=3))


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
    # last names for quarterbacks, team codes for teams
    add_names(fig, ax, [(row.get("qb", row["team"]).split(".", 1)[-1], row[x], row[y]) for row in rows])

    ax.xaxis.set_major_formatter(x_format)
    ax.yaxis.set_major_formatter(y_format)
    ax.locator_params(nbins=6, steps=[1, 2, 5, 10])
    ax.set_xlabel(x_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.set_ylabel(y_title, fontproperties=TEXT, fontsize=23, color=WHITE, labelpad=8)
    ax.tick_params(colors=WHITE, length=0, pad=8)
    for tick in ax.get_xticklabels() + ax.get_yticklabels():
        tick.set(fontproperties=TEXT, fontsize=18)
    ax.spines[:].set_visible(False)
    save(fig, name)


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
    """Two lists side by side: who beat our prediction and who fell short."""
    if not rows:
        return
    miss = sum(abs(row["difference"]) for row in rows) / len(rows)
    fig = new_image(title, f"Week {rows[0]['week']} predicted vs. real points. Average miss: {miss:.1f}", credit)
    over = [row for row in rows if row["difference"] >= 0]
    under = [row for row in rows if row["difference"] < 0][::-1]      # biggest miss first
    ax = fig.add_axes([0, 0.055, 1, 0.8])
    ax.set(xlim=(0, 1080), ylim=(1080, 0))
    ax.axis("off")
    step = min(980 / max(len(over), len(under)), 62)

    for left, heading, group in [(40, "Overperformed", over), (555, "Underperformed", under)]:
        ax.text(left + 6, 22, heading, fontproperties=HEADING, fontsize=32, color=YELLOW, va="center")
        for offset, column in [(300, "Predicted"), (383, "Actual"), (478, "+/-")]:
            ax.text(left + offset, 66, column, fontproperties=TEXT, fontsize=16, color=WHITE, ha="right", va="center")
        for i, row in enumerate(group):
            middle = 88 + step * (i + 0.5)
            ax.add_patch(Rectangle((left, middle - step / 2 + 2), 485, step - 4, color=DARK))
            add_logo(ax, row["team"], left + 32, middle, step * 0.92)
            ax.text(left + 62, middle, row["name"], fontproperties=TEXT, fontsize=19, color=WHITE, va="center")
            ax.add_patch(Rectangle((left + 398, middle - step / 2 + 7), 80, step - 14,
                                   color=GREEN if row["difference"] >= 0 else RED))
            for offset, value in [(290, f"{row['predicted']:.1f}"), (372, f"{row['actual']:.0f}"),
                                  (468, f"{row['difference']:+.1f}")]:
                ax.text(left + offset, middle, value, fontproperties=TEXT, fontsize=21, color=WHITE,
                        ha="right", va="center")
    save(fig, name)


# =======================================
# One image per question
# =======================================
if __name__ == "__main__":
    con = sqlite3.connect(FOLDER / "nfl.db")
    predict_last_week(con)

    results("def_results", run(con, "def_results"), "Defenses: hits and misses", CREDIT)
    results("k_results", run(con, "k_results"), "Kickers: hits and misses",
            CREDIT + ". Teams that switched kickers are left out")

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
    quadrant("team_blitz", run(con, "team_blitz_rate"), "blitz_rate", "sack_rate_blitzed",
             "Whose blitz gets home?", "Every defense's blitzes and sacks",
             "How often they blitz", "Blitzes that end in a sack",
             ["Pick their spots", "Blitz and finish", "Sit back", "All blitz, no sack"], FTN_CREDIT)
    quadrant("red_zone", run(con, "red_zone"), "trips_per_game", "td_rate",
             "Who finishes drives?", "Every offense inside the 20",
             "Red zone trips per game", "Trips that end in a touchdown",
             ["Rare but deadly", "Touchdown machines", "Stuck in the mud", "Kicker's best friend"], CREDIT, x_format="{x:.1f}")
    con.close()
