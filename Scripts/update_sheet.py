import sqlite3
from pathlib import Path

import gspread

SHEET_ID = "1khEb7gK_DpMH5u2MtL26LnrPuTLqLZ9E9CwYXHLK6Qw"
FOLDER = Path(__file__).resolve().parent.parent      # the NFL folder

# Each query file fills the tab with the same name
QUERIES = ["def_predictions", "k_predictions", "qb_predictions", "qb_hit_rate", "team_blitz_rate"]

# Connect to the Google Sheet and the database
gc = gspread.service_account()        # reads the key from ~/.config/gspread
sheet = gc.open_by_key(SHEET_ID)
tabs = {tab.title: tab for tab in sheet.worksheets()}
con = sqlite3.connect(FOLDER / "nfl.db")

for name in QUERIES:
    # Run the query
    sql = (FOLDER / "Queries" / f"{name}.sql").read_text()
    cursor = con.execute(sql)
    headers = [col[0] for col in cursor.description]
    rows = [list(row) for row in cursor.fetchall()]

    # Stop before touching the Sheet if something went wrong
    if not rows:
        raise SystemExit(f"{name} returned no rows, so its tab was not changed")

    # Replace what's in the tab, with the headers in row 1. New queries get a new tab
    tab = tabs.get(name) or sheet.add_worksheet(name, rows=100, cols=len(headers))
    tab.clear()
    tab.update([headers] + rows, "A1")
    print(f"{name}: wrote {len(rows)} rows")

con.close()
