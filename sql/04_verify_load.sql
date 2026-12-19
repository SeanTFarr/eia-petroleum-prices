/* =====================================================================
   04_verify_load.sql
   ---------------------------------------------------------------------
   Purpose : Check that a load looks right before building anything on it.
   Tables  : dbo.vSpotPrice, dbo.CrudeOil, dbo.HeatingOil, dbo.UlsdDiesel
   Run     : Any time after python/load_prices.py. Read-only.
   Date    : 2026-12-19
   ===================================================================== */

USE eiaPetroleum;
GO

/* ---------------------------------------------------------------------
   Query 1: Count, date range, and price range for each series
   ---------------------------------------------------------------------
   Compare LastDate with "Latest Data for" on the workbook's Contents tab.
   --------------------------------------------------------------------- */
SELECT Product,
       Location,
       Unit,                                 -- barrel or gallon: never compare Price across units
       COUNT(*)       AS PriceCount,
       MIN(PriceDate) AS FirstDate,
       MAX(PriceDate) AS LastDate,
       MIN(Price)     AS LowestPrice,
       MAX(Price)     AS HighestPrice
FROM dbo.vSpotPrice                          -- the long view: one row per date per series
GROUP BY Product, Location, Unit             -- one result row per series
ORDER BY Product, Location;

/* Expected (data through 2026-12-15): 11 rows. PriceCount only grows over time. */


/* ---------------------------------------------------------------------
   Query 2: The negative oil price
   ---------------------------------------------------------------------
   A real market event, not bad data.
   --------------------------------------------------------------------- */
SELECT PriceDate, WtiPerBarrel, BrentPerBarrel
FROM dbo.CrudeOil
WHERE WtiPerBarrel < 0;

/* Expected: one row, 2020-04-20, WTI = -36.980 */


/* ---------------------------------------------------------------------
   Query 3: The six prices that were $1.00 too high in the .xlsx download
   ---------------------------------------------------------------------
   Confirms we loaded the .xls values. See docs/setup-guide.md.
   --------------------------------------------------------------------- */
SELECT 'HeatingOil NY Harbor' AS Series,     -- text label: which series the row came from
       PriceDate,
       NyHarborPerGallon      AS Price
FROM dbo.HeatingOil
WHERE PriceDate IN ('2013-11-21', '2013-12-09')
UNION ALL                                    -- stack the next result underneath
SELECT 'UlsdDiesel Gulf Coast', PriceDate, GulfCoastPerGallon
FROM dbo.UlsdDiesel
WHERE PriceDate IN ('2013-12-24', '2013-12-31')
UNION ALL
SELECT 'UlsdDiesel Los Angeles', PriceDate, LosAngelesPerGallon
FROM dbo.UlsdDiesel
WHERE PriceDate IN ('2013-11-22', '2013-12-19')
ORDER BY Series, PriceDate;                  -- sorts the combined result

/* Expected: six rows, every price between 2.995 and 2.998 (not 3.99x) */


/* ---------------------------------------------------------------------
   Query 4: Biggest one-day moves in heating oil
   ---------------------------------------------------------------------
   A simple way to hunt for typos like the ones above: a bad price shows up
   as a big jump followed by a big drop back.

   The CTE (WITH ...) is a named, temporary result. We need it because SQL Server
   runs WHERE before window functions such as LAG, so WHERE can't see PriorPrice
   in the same SELECT. The CTE calculates it first; the outer query then filters on it.
   --------------------------------------------------------------------- */
WITH DailyChange AS (
    SELECT PriceDate,
           NyHarborPerGallon AS Price,
           -- LAG looks back one row, in date order, to get the previous trading day's price
           LAG(NyHarborPerGallon) OVER (ORDER BY PriceDate) AS PriorPrice
    FROM dbo.HeatingOil
    WHERE NyHarborPerGallon IS NOT NULL
)
SELECT TOP (10)
       PriceDate,
       PriorPrice,
       Price,
       Price - PriorPrice AS Change
FROM DailyChange
WHERE PriorPrice IS NOT NULL                 -- the very first date has nothing before it
ORDER BY ABS(Price - PriorPrice) DESC;       -- ABS ignores the sign, so drops and jumps rank together
