"""
load_prices.py
----------------------------------------------------------------------
Purpose : Download EIA's daily spot price workbook and load it into the
          eiaPetroleum database. The SAME script does the first load and
          every refresh, because EIA's file always has the full history.

Run it  : from the project folder, in PowerShell
              .\\.venv\\Scripts\\python.exe python\\load_prices.py
          To reload the copy already in data\\ without downloading again:
              .\\.venv\\Scripts\\python.exe python\\load_prices.py --no-download

Steps   : 1. download   2. read and check   3. stage   4. update + insert
          5. verify     6. commit (save)
          If anything fails before step 6, the database is left as it was.
----------------------------------------------------------------------
"""

import sys
import urllib.request            # built in: downloads files
from decimal import Decimal      # built in: exact decimal numbers (float is approximate)
from pathlib import Path         # built in: file paths that work from any folder

import pyodbc                    # talks to SQL Server
import xlrd                      # reads the old .xls format (openpyxl only reads .xlsx)

# --- Settings ---------------------------------------------------------

SOURCE_URL = "https://www.eia.gov/dnav/pet/xls/PET_PRI_SPT_S1_D.xls"

# __file__ is this script. parent = python\ folder, parent.parent = project folder.
PROJECT_FOLDER = Path(__file__).resolve().parent.parent
XLS_PATH = PROJECT_FOLDER / "data" / "PET_PRI_SPT_S1_D.xls"

# Trusted_Connection = sign in with your Windows account, so no password in the code.
# TrustServerCertificate = accept the local server's self-signed certificate.
CONNECTION_STRING = (
    "DRIVER={ODBC Driver 18 for SQL Server};"
    "SERVER=localhost;DATABASE=eiaPetroleum;"
    "Trusted_Connection=yes;TrustServerCertificate=yes;"
)

# Which tab feeds which table, and which EIA series feeds which column.
# We match on EIA's series ID rather than column position, so prices can't
# land in the wrong column if EIA ever reorders the tab.
TABLES = {
    "CrudeOil": ("Data 1", {
        "RWTC": "WtiPerBarrel",
        "RBRTE": "BrentPerBarrel",
    }),
    "ConventionalGasoline": ("Data 2", {
        "EER_EPMRU_PF4_Y35NY_DPG": "NyHarborPerGallon",
        "EER_EPMRU_PF4_RGC_DPG": "GulfCoastPerGallon",
    }),
    "RbobGasoline": ("Data 3", {
        "EER_EPMRR_PF4_Y05LA_DPG": "LosAngelesPerGallon",
    }),
    "HeatingOil": ("Data 4", {
        "EER_EPD2F_PF4_Y35NY_DPG": "NyHarborPerGallon",
    }),
    "UlsdDiesel": ("Data 5", {
        "EER_EPD2DXL0_PF4_Y35NY_DPG": "NyHarborPerGallon",
        "EER_EPD2DXL0_PF4_RGC_DPG": "GulfCoastPerGallon",
        "EER_EPD2DC_PF4_Y05LA_DPG": "LosAngelesPerGallon",
    }),
    "JetFuel": ("Data 6", {
        "EER_EPJK_PF4_RGC_DPG": "GulfCoastPerGallon",
    }),
    "Propane": ("Data 7", {
        "EER_EPLLPA_PF4_Y44MB_DPG": "MontBelvieuPerGallon",
    }),
}


# --- Step 1: download -------------------------------------------------

def download_workbook():
    """Save EIA's workbook to data\\, replacing the previous copy."""
    print(f"Downloading {SOURCE_URL}")
    with urllib.request.urlopen(SOURCE_URL, timeout=120) as response:
        content = response.read()

    # Every real .xls file starts with these bytes. Websites sometimes return an
    # error PAGE instead of the file, and this stops us from overwriting a good copy.
    if not content.startswith(b"\xD0\xCF\x11\xE0"):
        raise ValueError("The download is not an .xls file. EIA may have moved it.")

    XLS_PATH.parent.mkdir(exist_ok=True)
    XLS_PATH.write_bytes(content)
    print(f"Saved {len(content):,} bytes to {XLS_PATH}")


# --- Step 2: read and check -------------------------------------------

def read_tab(workbook, tab_name, series_to_column):
    """Return one tab as a list of rows: [date, price, price, ...]."""
    sheet = workbook.sheet_by_name(tab_name)

    # Layout of every data tab (xlrd counts rows from 0):
    #   row 0 = title, row 1 = series IDs, row 2 = descriptions, row 3 onward = data
    series_ids = sheet.row_values(1)
    missing = [s for s in series_to_column if s not in series_ids]
    if missing:
        raise ValueError(f"{tab_name}: expected series not found: {missing}")
    positions = [series_ids.index(s) for s in series_to_column]

    rows = []
    for r in range(3, sheet.nrows):
        raw_date = sheet.cell_value(r, 0)
        if raw_date == "":
            continue                         # skip blank lines

        # Excel stores dates as day numbers (46373 = 2026-12-17); convert to a real date.
        price_date = xlrd.xldate_as_datetime(raw_date, workbook.datemode).date()

        prices = []
        for p in positions:
            value = sheet.cell_value(r, p)
            # Blank cell -> None, which SQL Server stores as NULL.
            # Otherwise format to 3 decimals as text first, so Decimal is exact.
            prices.append(None if value == "" else Decimal(f"{value:.3f}"))

        # Keep the date only if at least one series has a price.
        if any(price is not None for price in prices):
            rows.append([price_date, *prices])   # * unpacks the list into separate items

    if not rows:
        raise ValueError(f"{tab_name}: no price rows found")

    # A set keeps only unique values, so a shorter set means duplicate dates.
    if len({row[0] for row in rows}) != len(rows):
        raise ValueError(f"{tab_name}: duplicate dates found")
    return rows


# --- Steps 3 to 5: stage, update + insert, verify ---------------------

def load_table(cursor, table, columns, rows):
    """Load one table. Returns (rows inserted, rows updated)."""

    # Table and column names come only from TABLES above, never from the download,
    # so building SQL text with them is safe. The VALUES are always passed as ?
    # parameters, which keeps data separate from the SQL command.
    column_list = ", ".join(columns)
    placeholders = ", ".join("?" for _ in range(len(columns) + 1))

    # Step 3: empty the staging table, then fill it with the whole file.
    cursor.execute(f"TRUNCATE TABLE stg.{table}")
    cursor.executemany(
        f"INSERT INTO stg.{table} (PriceDate, {column_list}) VALUES ({placeholders})",
        rows,
    )

    # Step 4a: UPDATE dates we already have where EIA has revised a price.
    # IS DISTINCT FROM means "is different", and unlike <> it handles NULLs properly.
    # (NULL <> 5 is neither true nor false in SQL, so <> would miss that change.)
    set_list = ", ".join(f"{c} = s.{c}" for c in columns)
    changed = " OR ".join(f"t.{c} IS DISTINCT FROM s.{c}" for c in columns)
    cursor.execute(f"""
        UPDATE t
        SET {set_list}
        FROM dbo.{table} AS t
        JOIN stg.{table} AS s ON s.PriceDate = t.PriceDate
        WHERE {changed}
    """)
    updated = cursor.rowcount

    # Step 4b: INSERT the dates we don't have yet.
    cursor.execute(f"""
        INSERT INTO dbo.{table} (PriceDate, {column_list})
        SELECT s.PriceDate, {", ".join("s." + c for c in columns)}
        FROM stg.{table} AS s
        WHERE NOT EXISTS (SELECT 1 FROM dbo.{table} AS t WHERE t.PriceDate = s.PriceDate)
    """)
    inserted = cursor.rowcount

    # Step 5: verify. EXCEPT returns staging rows with no exact match in the final
    # table. After a good load there are none.
    cursor.execute(f"""
        SELECT COUNT(*) FROM (
            SELECT PriceDate, {column_list} FROM stg.{table}
            EXCEPT
            SELECT PriceDate, {column_list} FROM dbo.{table}
        ) AS unmatched
    """)
    unmatched = cursor.fetchone()[0]
    if unmatched:
        raise ValueError(f"{table}: {unmatched} rows did not load correctly")

    # Dates we hold that EIA's file no longer has. We report these and never delete
    # them automatically, because that decision deserves a person.
    cursor.execute(f"SELECT COUNT(*) FROM dbo.{table}")
    extra = cursor.fetchone()[0] - len(rows)
    if extra:
        print(f"  WARNING {table}: {extra} date(s) in the database are not in EIA's file")

    return inserted, updated


# --- Run everything in order ------------------------------------------

def main():
    if "--no-download" not in sys.argv:
        download_workbook()

    # Read and check every tab BEFORE touching the database.
    workbook = xlrd.open_workbook(str(XLS_PATH))
    data = {table: read_tab(workbook, tab, series)
            for table, (tab, series) in TABLES.items()}

    # autocommit=False puts all 7 tables in one transaction: all of them load, or none do.
    connection = pyodbc.connect(CONNECTION_STRING, autocommit=False)
    try:
        cursor = connection.cursor()
        cursor.fast_executemany = True       # send rows in bulk rather than one at a time

        print(f"{'Table':<22}{'In file':>9}{'Inserted':>10}{'Updated':>9}  Latest date")
        for table, rows in data.items():
            columns = list(TABLES[table][1].values())
            inserted, updated = load_table(cursor, table, columns, rows)
            latest = max(row[0] for row in rows)
            print(f"{table:<22}{len(rows):>9,}{inserted:>10,}{updated:>9,}  {latest}")

        connection.commit()                  # Step 6: save everything
        print("Done. All tables verified and saved.")
    except Exception:
        connection.rollback()                # undo everything from this run
        print("FAILED. No changes were saved.")
        raise                                # still show the full error
    finally:
        connection.close()                   # runs whether it worked or not


if __name__ == "__main__":                   # only when run directly, not when imported
    main()
