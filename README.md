# EIA Petroleum Prices

A learning and portfolio repo for analyzing petroleum prices from the U.S. Energy
Information Administration (EIA): daily spot (wholesale) prices back to 1986, and weekly
retail (pump) prices back to 1990. Python scripts download the data and load it into a
SQL Server database.

## What's in the data
**Spot prices:** seven tables holding 11 daily price series. These are wholesale prices
for bulk fuel at trading hubs.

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

**Retail prices:** one table, `RetailPrice`, holding 42 weekly series. These are average
pump prices in $ per gallon, including taxes.

| Fuel and grade | Areas | Starts |
|----------------|-------|--------|
| Regular gasoline | U.S., 9 regions, 9 states, 10 cities | 1990 |
| Midgrade and premium gasoline | U.S. only | 1994 |
| Diesel | U.S., 9 regions, California | 1994 |

Retail areas overlap (the U.S. includes every region), so filter to one area before averaging.

**Pump vs. spot:** the view `vPumpVsSpot` matches each Monday's pump price for regular gasoline
with the previous week's average spot price, for the Gulf Coast and New York, from 2008 on.

## What's in here
| Folder    | Contents |
|-----------|----------|
| `sql/`    | Scripts to create the database, tables, and view, verify a load, and analyze prices |
| `python/` | Loaders for spot and retail prices, the weekly refresh script, and the package list |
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
.\.venv\Scripts\python.exe python\load_prices.py     # spot prices
.\.venv\Scripts\python.exe python\load_retail.py     # retail prices
```

## Data source
Source: U.S. Energy Information Administration.
- [Spot Prices for Crude Oil and Petroleum Products](https://www.eia.gov/dnav/pet/pet_pri_spt_s1_d.htm)
  ([.xls download](https://www.eia.gov/dnav/pet/xls/PET_PRI_SPT_S1_D.xls))
- [Gasoline and Diesel Fuel Update](https://www.eia.gov/petroleum/gasdiesel/) (retail prices)

See EIA's [copyright and reuse page](https://www.eia.gov/about/copyrights_reuse.php).

## Status
Database loaded and refreshed weekly. Analysis so far: price anomaly checks, crude vs.
gasoline, and spot vs. pump prices. December 2026.
