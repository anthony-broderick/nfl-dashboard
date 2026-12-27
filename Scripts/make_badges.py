"""Draws a chalk badge for every team: main color, chalk abbreviation. Saved in Assets/badges."""
from pathlib import Path

import nflreadpy as nfl
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder
SIZE = 600          # pixels
READABLE = 4.5      # contrast the lettering needs against the background (web accessibility standard)
OLD_CODES = ["LAR", "OAK", "SD", "STL"]      # teams that moved, or a second code for the same team


def brightness(color):
    parts = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    r, g, b = [p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4 for p in parts]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(one, two):
    high, low = sorted([brightness(one), brightness(two)], reverse=True)
    return (high + 0.05) / (low + 0.05)


def is_colorful(color):
    parts = [int(color[i:i + 2], 16) for i in (1, 3, 5)]
    return max(parts) - min(parts) > 60      # grays look like dirty white, so use white instead


def pick_chalk(main, second):
    """The team's second color if it is easy to read on the main one, otherwise white."""
    if is_colorful(second) and contrast(main, second) >= READABLE:
        return second
    return "#ffffff" if contrast(main, "#ffffff") >= 3 else second      # white is lost on the Saints' gold


def draw_badge(team, main, chalk):
    noise = np.random.default_rng(sum(map(ord, team)))      # same chalk marks every time
    badge = Image.new("RGBA", (SIZE, SIZE))
    ImageDraw.Draw(badge).rounded_rectangle([6, 6, SIZE - 6, SIZE - 6], 120, fill=main)

    ink = Image.new("L", (SIZE, SIZE))
    pen = ImageDraw.Draw(ink)
    pen.rounded_rectangle([26, 26, SIZE - 26, SIZE - 26], 102, outline=255, width=20)
    size = 400
    while True:      # shrink the letters until they fit inside the ring
        font = ImageFont.truetype(FOLDER / "Assets" / "fonts" / "Schoolbell-Regular.ttf", size)
        left, top, right, bottom = pen.textbbox((0, 0), team, font=font, stroke_width=6)
        if right - left <= SIZE - 120 and bottom - top <= SIZE - 160:
            break
        size -= 5
    pen.text(((SIZE - left - right) / 2, (SIZE - top - bottom) / 2), team, font=font, fill=255,
             stroke_width=6, stroke_fill=255)

    # rough edges and small gaps, like chalk on a board
    grain = Image.fromarray(noise.integers(0, 256, (SIZE // 3, SIZE // 3), dtype=np.uint8)).resize((SIZE, SIZE))
    grain = np.asarray(grain.filter(ImageFilter.GaussianBlur(1.5)), dtype=float)
    soft = np.asarray(ink.filter(ImageFilter.GaussianBlur(4)), dtype=float)
    mask = np.clip((soft + (grain - 128) * 0.9 - 90) * 4, 0, 255) * np.where(grain < 78, 0.45, 1)
    badge.paste(Image.new("RGBA", badge.size, chalk), mask=Image.fromarray(mask.astype(np.uint8)))
    return badge


if __name__ == "__main__":
    out = FOLDER / "Assets" / "badges"
    out.mkdir(exist_ok=True)
    for row in nfl.load_teams().to_dicts():
        team, main, second = row["team_abbr"], row["team_color"], row["team_color2"]
        if team in OLD_CODES:
            continue
        chalk = pick_chalk(main, second)
        assert contrast(main, chalk) >= 3, f"{team} is hard to read: {main} with {chalk}"
        draw_badge(team, main, chalk).resize((300, 300), Image.LANCZOS).save(out / f"{team}.png")
        print(team, main, second, "->", chalk, round(contrast(main, chalk), 1))
