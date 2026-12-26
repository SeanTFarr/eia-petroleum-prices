# EIA Petroleum Prices – Project notes for Claude

<!-- My personal preferences (skill levels, how to respond, check-before-changing rules)
     live in the parent folder's CLAUDE.md (C:\Users\kyobu\Projects\CLAUDE.md),
     which Claude Code also loads here. This file is only for THIS project. -->

## Purpose
Practice repo for SQL, Power BI, and Python using EIA daily petroleum spot
prices (1986 to present) and weekly retail pump prices (1990 to present). Also a first example of loading and refreshing
data from a public source.

## Environment
- Database: eiaPetroleum on local SQL Server 2025, server `localhost`
- Connecting: self-signed certificate. Use "Trust server certificate" in SSMS/VS Code, or `-C` with sqlcmd
- Python: 3.14, in this project's `.venv`. Run scripts with `.\.venv\Scripts\python.exe`
- Refresh: `.\.venv\Scripts\python.exe python\load_prices.py` (spot) and `python\load_retail.py` (retail)
- Schedule: Windows task "EIA Petroleum Weekly Refresh", daily 6:00 PM (wake to run on), runs python/refresh_prices.ps1.
  Changed from weekly (Thursdays) on 2026-12-25 after a stopped run would have waited a week to retry. The name still
  says "Weekly" on purpose: renaming means re-creating the task.
  It uses the full project path, so moving or renaming this folder breaks it. Check logs/refresh.log for results.

## Folder layout
- sql/     – numbered scripts. Setup: 01-03, 07, 09. Verify: 04. Analysis: 05, 06, 08
- python/  – load_prices.py (spot), load_retail.py (retail; imports settings from load_prices.py),
  refresh_prices.ps1 (scheduled wrapper, runs both), requirements.txt
- logs/    – refresh.log; ignored by git
- docs/    – setup-guide.md
- data/    – downloaded workbooks; ignored by git

## Data notes
- Spot source of truth: EIA's .xls (PET_PRI_SPT_S1_D.xls). Do NOT load data/eiaPetroleumPrices.xlsx:
  six Nov-Dec 2013 heating oil and diesel prices in it look $1.00 too high. Details in docs/setup-guide.md.
- Spot = wholesale, daily, at trading hubs. Retail = pump price, weekly (Mondays), includes taxes.
- RetailPrice is long: 42 series by Fuel, Grade, Area. Areas overlap (U.S. includes regions; East Coast includes
  New England), so never average across them. Midgrade and premium are U.S. only. Diesel's Grade is 'N/A'.
- vPumpVsSpot (view for Power BI): one row per Monday per market (Gulf Coast, New York), 2008 on. Pump price vs the
  average spot price of the 7 days before. Markup includes taxes. Use it instead of the slow range join in sql/08.
- RetailPrice has three known gaps: U.S. regular 1990-12-10 to 1991-01-14, Miami 2017-09-11, Houston 2024-07-08.
- CrudeOil is $ per barrel; everything else is $ per gallon (42 gallons = 1 barrel).
- NULL means EIA's file has no price for that date, not zero.
- Missing days: EIA's file has large gaps, mostly 1994-2006, with smaller ones in some other years (e.g. WTI in 2011).
  Example: WTI has 165 prices in 1999; a full year has about 250. The cause is unknown.
  Check day counts before comparing years, and guard row-based moving averages (see sql/06_crude_vs_gasoline.sql).
- WTI = -36.98 on 2020-04-20 is real. Don't filter it out.
- Unconfirmed prices, kept as EIA published them (see sql/05_price_anomalies.sql):
  - 2022-10-19 NY Harbor diesel, 4.027: suspicious. Only day since 2006 it was over 10 cents below heating oil.
  - 2022-11-02 NY Harbor heating oil, 3.483: probably real. NY Harbor diesel dipped the same day.
- Series start on different dates, so check coverage before comparing products.
- The separate GasOilPrices database (monthly data) is not part of this project.

## Conventions
- SQL files: comment every clause; header comment with purpose, tables used, date.
- After each load, run sql/04_verify_load.sql before building on the data.
- Never commit data files, database backups, or credentials.
