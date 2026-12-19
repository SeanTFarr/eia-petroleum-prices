# EIA Petroleum Prices

A learning and portfolio repo for analyzing daily petroleum spot prices from the
U.S. Energy Information Administration (EIA), going back to 1986. A Python script
downloads the data and loads it into a SQL Server database.

## What's in the data
Seven tables holding 11 daily price series:

| Table | Locations | Unit | Starts |
|-------|-----------|------|--------|
| `CrudeOil` | WTI (Cushing, OK), Brent (Europe) | $ per barrel | 1986 |
| `ConventionalGasoline` | New York Harbor, U.S. Gulf Coast | $ per gallon | 1986 |
| `RbobGasoline` | Los Angeles | $ per gallon | 2003 |
| `HeatingOil` | New York Harbor | $ per gallon | 1986 |
| `UlsdDiesel` | New York Harbor, U.S. Gulf Coast, Los Angeles | $ per gallon | 1996 |
| `JetFuel` | U.S. Gulf Coast | $ per gallon | 1990 |
| `Propane` | Mont Belvieu, TX | $ per gallon | 1992 |

The view `vSpotPrice` stacks all 11 series into one list for Power BI.

## What's in here
| Folder    | Contents |
|-----------|----------|
| `sql/`    | Scripts to create the database, tables, and view, verify a load, and analyze prices |
| `python/` | `load_prices.py` (download and load) and its package list |
| `docs/`   | Step-by-step setup guide |
| `data/`   | Downloaded workbooks (not stored in git) |

## Repo files
| File         | Purpose |
|--------------|---------|
| `README.md`  | This file: what the repo is and what's in it |
| `CLAUDE.md`  | Project notes Claude Code reads at the start of each session |
| `.gitignore` | Files git should never track (data, secrets, temp files) |

## Getting started
Follow [docs/setup-guide.md](docs/setup-guide.md). Once set up, refresh the data with:

```powershell
.\.venv\Scripts\python.exe python\load_prices.py
```

## Data source
Source: U.S. Energy Information Administration,
[Spot Prices for Crude Oil and Petroleum Products](https://www.eia.gov/dnav/pet/pet_pri_spt_s1_d.htm)
([.xls download](https://www.eia.gov/dnav/pet/xls/PET_PRI_SPT_S1_D.xls)).
See EIA's [copyright and reuse page](https://www.eia.gov/about/copyrights_reuse.php).

## Status
Database loaded and refreshed weekly. Analysis started with price anomaly checks and
a crude vs. gasoline comparison. December 2026.
