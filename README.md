# NFL Stats Dashboard

[Website](https://anthony-broderick.github.io/nfl-dashboard/)

Which quarterbacks get hit the most, and does blitzing them make it worse?

[Open the live chart on Tableau Public](https://public.tableau.com/app/profile/anthony.broderick/viz/HitRatevsBlitzed/HitRateWhenBlitzed)

## How it works

1. GitHub Actions runs the scripts every Tuesday and Thursday in season.
2. `load_data.py` downloads play-by-play and charting data into SQLite.
3. `update_sheet.py` runs my SQL query and writes the results to Google Sheets.
4. Tableau Public reads the Sheet and refreshes the chart.

## The stat

**Sack + hit rate** is the share of dropbacks where the QB was sacked or hit.
It is split by whether the defense blitzed, for QBs with at least 100 dropbacks.

## Built with

Python, SQL (SQLite), Google Sheets, GitHub Actions, Tableau Public

## What I learned

WRITE THIS PART YOURSELF

## Data

[nflverse](https://github.com/nflverse) and FTN Data (CC BY-SA 4.0)