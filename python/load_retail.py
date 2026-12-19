"""
load_retail.py
----------------------------------------------------------------------
Purpose : Download EIA's weekly RETAIL (pump) prices and load them into
          dbo.RetailPrice. Works like load_prices.py: the same script does
          the first load and every refresh.

Run it  : from the project folder, in PowerShell
              .\\.venv\\Scripts\\python.exe python\\load_retail.py
          Add --no-download to reuse the copies already in data\\.

Steps   : 1. download   2. read and check   3. stage   4. update + insert
          5. verify     6. commit (save)
          If anything fails before step 6, the database is left as it was.
----------------------------------------------------------------------
"""

import sys
import urllib.request
from decimal import Decimal

import pyodbc
import xlrd

# Reuse two settings from our other script, so they're only written down once.
from load_prices import CONNECTION_STRING, PROJECT_FOLDER

# --- Settings ---------------------------------------------------------

BASE_URL = "https://www.eia.gov/dnav/pet/xls/"

# EIA's area code -> (AreaType, Area). The code is part of every series ID.
AREAS = {
    "NUS":   ("U.S.", "U.S."),
    # Regions. The three "Atlantic / New England" areas are parts of the East Coast.
    "R10":   ("Region", "East Coast"),
    "R1X":   ("Region", "New England"),
    "R1Y":   ("Region", "Central Atlantic"),
    "R1Z":   ("Region", "Lower Atlantic"),
    "R20":   ("Region", "Midwest"),
    "R30":   ("Region", "Gulf Coast"),
    "R40":   ("Region", "Rocky Mountain"),
    "R50":   ("Region", "West Coast"),
    "R5XCA": ("Region", "West Coast except California"),
    # States (EIA publishes only these nine)
    "SCA":   ("State", "California"),
    "SCO":   ("State", "Colorado"),
    "SFL":   ("State", "Florida"),
    "SMA":   ("State", "Massachusetts"),
    "SMN":   ("State", "Minnesota"),
    "SNY":   ("State", "New York"),
    "SOH":   ("State", "Ohio"),
    "STX":   ("State", "Texas"),
    "SWA":   ("State", "Washington"),
    # Cities
    "YBOS":  ("City", "Boston"),
    "YORD":  ("City", "Chicago"),
    "YCLE":  ("City", "Cleveland"),
    "YDEN":  ("City", "Denver"),
    "Y44HO": ("City", "Houston"),
    "Y05LA": ("City", "Los Angeles"),
    "YMIA":  ("City", "Miami"),
    "Y35NY": ("City", "New York City"),
    "Y05SF": ("City", "San Francisco"),
    "Y48SE": ("City", "Seattle"),
}

ALL_AREAS = list(AREAS)                                 # every code above
DIESEL_AREAS = [code for code in AREAS                  # U.S., the regions, and California
                if AREAS[code][0] in ("U.S.", "Region") or code == "SCA"]

# One line per group of series: file name, start of the series ID, Fuel, Grade, area codes.
# A full ID looks like EMM_EPMR_PTE_NUS_DPG = regular gasoline, U.S.
GROUPS = [
    ("PET_PRI_GND_A_EPMR_PTE_DPGAL_W.xls",  "EMM_EPMR_PTE_",  "Gasoline", "Regular",  ALL_AREAS),
    ("PET_PRI_GND_A_EPD2D_PTE_DPGAL_W.xls", "EMD_EPD2D_PTE_", "Diesel",   "N/A",      DIESEL_AREAS),
    # This file also repeats U.S. regular and diesel, so we take only the other two grades.
    ("PET_PRI_GND_DCUS_NUS_W.xls",          "EMM_EPMM_PTE_",  "Gasoline", "Midgrade", ["NUS"]),
    ("PET_PRI_GND_DCUS_NUS_W.xls",          "EMM_EPMP_PTE_",  "Gasoline", "Premium",  ["NUS"]),
]


# --- Step 1: download -------------------------------------------------

def download_files():
    """Save the retail workbooks to data\\."""
    # A set {...} keeps unique names, so the file listed twice downloads once.
    for name in sorted({group[0] for group in GROUPS}):
        print(f"Downloading {BASE_URL}{name}")
        with urllib.request.urlopen(BASE_URL + name, timeout=120) as response:
            content = response.read()

        # Every real .xls starts with these bytes; an error page would not.
        if not content.startswith(b"\xD0\xCF\x11\xE0"):
            raise ValueError(f"{name} is not an .xls file. EIA may have moved it.")
        (PROJECT_FOLDER / "data" / name).write_bytes(content)


# --- Step 2: read and check -------------------------------------------

def read_workbook(name):
    """Return every series in a workbook: {series ID: [(date, price), ...]}."""
    workbook = xlrd.open_workbook(str(PROJECT_FOLDER / "data" / name))
    all_series = {}

    for sheet in workbook.sheets():
        if not sheet.name.startswith("Data"):
            continue                                    # skip the Contents tab

        # Layout: row 1 = series IDs, row 3 onward = data, column 0 = date
        for col in range(1, sheet.ncols):
            prices = []
            for r in range(3, sheet.nrows):
                raw_date = sheet.cell_value(r, 0)
                value = sheet.cell_value(r, col)
                if raw_date == "" or value == "":
                    continue                            # no price that week, so no row
                price_date = xlrd.xldate_as_datetime(raw_date, workbook.datemode).date()
                prices.append((price_date, Decimal(f"{value:.3f}")))
            all_series[sheet.cell_value(1, col)] = prices
    return all_series


def build_rows():
    """Turn the workbooks into table rows: (date, fuel, grade, area type, area, price)."""
    workbooks = {name: read_workbook(name) for name in {group[0] for group in GROUPS}}

    rows = []
    for name, id_start, fuel, grade, codes in GROUPS:
        for code in codes:
            series_id = f"{id_start}{code}_DPG"
            prices = workbooks[name].get(series_id)     # .get returns None if it's missing
            if not prices:
                raise ValueError(f"{name}: expected series not found or empty: {series_id}")
            area_type, area = AREAS[code]
            for price_date, price in prices:
                rows.append((price_date, fuel, grade, area_type, area, price))

    # The same combination the primary key uses. A shorter set means duplicates.
    if len({(r[0], r[1], r[2], r[4]) for r in rows}) != len(rows):
        raise ValueError("Duplicate date and series combinations found")
    return rows


# --- Steps 3 to 5: stage, update + insert, verify ---------------------

# How a staging row (s) is matched to a final row (t): the four key columns
MATCH = "t.Fuel = s.Fuel AND t.Grade = s.Grade AND t.Area = s.Area AND t.PriceDate = s.PriceDate"


def load_rows(cursor, rows):
    """Load the table. Returns (rows inserted, rows updated)."""

    # Step 3: empty the staging table, then fill it with everything from the files.
    cursor.execute("TRUNCATE TABLE stg.RetailPrice")
    cursor.executemany(
        "INSERT INTO stg.RetailPrice (PriceDate, Fuel, Grade, AreaType, Area, Price) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        rows,
    )

    # Step 4a: update prices EIA has revised. Price can't be NULL here, so <> is safe.
    cursor.execute(f"""
        UPDATE t
        SET Price = s.Price
        FROM dbo.RetailPrice AS t
        JOIN stg.RetailPrice AS s ON {MATCH}
        WHERE t.Price <> s.Price
    """)
    updated = cursor.rowcount

    # Step 4b: insert rows we don't have yet.
    cursor.execute(f"""
        INSERT INTO dbo.RetailPrice (PriceDate, Fuel, Grade, AreaType, Area, Price)
        SELECT s.PriceDate, s.Fuel, s.Grade, s.AreaType, s.Area, s.Price
        FROM stg.RetailPrice AS s
        WHERE NOT EXISTS (SELECT 1 FROM dbo.RetailPrice AS t WHERE {MATCH})
    """)
    inserted = cursor.rowcount

    # Step 5: verify. EXCEPT returns staging rows with no exact match in the final table.
    cursor.execute("""
        SELECT COUNT(*) FROM (
            SELECT PriceDate, Fuel, Grade, AreaType, Area, Price FROM stg.RetailPrice
            EXCEPT
            SELECT PriceDate, Fuel, Grade, AreaType, Area, Price FROM dbo.RetailPrice
        ) AS unmatched
    """)
    unmatched = cursor.fetchone()[0]
    if unmatched:
        raise ValueError(f"RetailPrice: {unmatched} rows did not load correctly")

    # Rows we hold that EIA's files no longer have: report them, never delete automatically.
    cursor.execute("SELECT COUNT(*) FROM dbo.RetailPrice")
    extra = cursor.fetchone()[0] - len(rows)
    if extra:
        print(f"  WARNING RetailPrice: {extra} row(s) in the database are not in EIA's files")

    return inserted, updated


# --- Run everything in order ------------------------------------------

def main():
    if "--no-download" not in sys.argv:
        download_files()

    rows = build_rows()                                 # check the files BEFORE touching the database

    connection = pyodbc.connect(CONNECTION_STRING, autocommit=False)
    try:
        cursor = connection.cursor()
        cursor.fast_executemany = True                  # send rows in bulk
        inserted, updated = load_rows(cursor, rows)
        connection.commit()                             # Step 6: save everything
        latest = max(row[0] for row in rows)
        print(f"RetailPrice: {len(rows):,} in files, {inserted:,} inserted, "
              f"{updated:,} updated, latest date {latest}")
        print("Done. Retail prices verified and saved.")
    except Exception:
        connection.rollback()                           # undo everything from this run
        print("FAILED. No retail changes were saved.")
        raise
    finally:
        connection.close()


if __name__ == "__main__":
    main()
