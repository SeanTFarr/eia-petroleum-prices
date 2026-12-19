/* =====================================================================
   06_crude_vs_gasoline.sql
   ---------------------------------------------------------------------
   Purpose : Compare crude oil with gasoline over time, and track the spread
             (gasoline price minus crude price, in dollars per gallon).
   Tables  : dbo.CrudeOil (WTI), dbo.ConventionalGasoline (US Gulf Coast)
   Run     : Any time. Read-only.
   Date    : 2026-12-19

   Keep in mind
   - Crude is priced per BARREL and gasoline per GALLON, so crude is divided by 42.
   - EIA's file has many missing days, mostly 1994-2006. See the SpanDays guard below.
   - The choice of crude matters. The 2012 average spread is 0.574 with WTI but
     0.154 with Brent (on dates when all three prices exist).
   - The spread is not refinery profit. It ignores operating costs and the other
     fuels made from each barrel.
   ===================================================================== */

USE eiaPetroleum;
GO

/* ---------------------------------------------------------------------
   Query 1: Daily prices, spread, and a 30-row moving average
   ---------------------------------------------------------------------
   A moving average smooths out daily noise so the trend is easier to see.
   SQL counts ROWS, not days. Thirty rows normally cover about 6 weeks, but
   where days are missing they can stretch much further (175 days in 1999).
   SpanDays measures that, and the average is left blank when it's over 50.
   --------------------------------------------------------------------- */

-- Step 1: put both prices on the same row, in the same unit
WITH Daily AS (
    SELECT c.PriceDate,
           c.WtiPerBarrel / 42.0                        AS CrudePerGallon,   -- 42 gallons in a barrel
           g.GulfCoastPerGallon                         AS GasolinePerGallon,
           g.GulfCoastPerGallon - c.WtiPerBarrel / 42.0 AS Spread
    FROM dbo.CrudeOil AS c
    JOIN dbo.ConventionalGasoline AS g       -- inner join: keeps only dates found in BOTH tables
      ON g.PriceDate = c.PriceDate
    WHERE c.WtiPerBarrel IS NOT NULL         -- and only dates when both prices exist
      AND g.GulfCoastPerGallon IS NOT NULL
),
-- Step 2: add the window functions
Smoothed AS (
    SELECT PriceDate, CrudePerGallon, GasolinePerGallon, Spread,
           -- average of this row and the 29 before it = 30 rows
           AVG(Spread) OVER (ORDER BY PriceDate
                             ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS SpreadAvg30,
           -- calendar days those 30 rows cover (LAG looks back 29 rows)
           DATEDIFF(day, LAG(PriceDate, 29) OVER (ORDER BY PriceDate), PriceDate) AS SpanDays
    FROM Daily
)
-- Step 3: round, and show the average only when it's trustworthy
SELECT PriceDate,
       CAST(CrudePerGallon    AS decimal(9,3)) AS CrudePerGallon,
       CAST(GasolinePerGallon AS decimal(9,3)) AS GasolinePerGallon,
       CAST(Spread            AS decimal(9,3)) AS Spread,
       -- no ELSE, so it returns NULL when there are gaps or fewer than 30 rows so far.
       -- 50 is our choice: in years without gaps, 30 rows never covered more than 49 days.
       CASE WHEN SpanDays <= 50 THEN CAST(SpreadAvg30 AS decimal(9,3)) END AS SpreadAvg30
FROM Smoothed
ORDER BY PriceDate DESC;                     -- newest first

/* Result (data through 2026-12-15): 8,705 rows, 6,367 with an average.
   Highest average: 1.451 on 2026-09-30. Lowest: -0.155 on 2008-12-10. */


/* ---------------------------------------------------------------------
   Query 2: Yearly summary
   ---------------------------------------------------------------------
   Check TradingDays before trusting a year. A full year has about 250; a low
   number means the average covers only part of the year.
   --------------------------------------------------------------------- */
SELECT YEAR(c.PriceDate) AS PriceYear,
       COUNT(*)          AS TradingDays,     -- dates when both prices exist
       CAST(AVG(c.WtiPerBarrel / 42.0)                        AS decimal(9,3)) AS AvgCrudePerGallon,
       CAST(AVG(g.GulfCoastPerGallon)                         AS decimal(9,3)) AS AvgGasolinePerGallon,
       CAST(AVG(g.GulfCoastPerGallon - c.WtiPerBarrel / 42.0) AS decimal(9,3)) AS AvgSpread
FROM dbo.CrudeOil AS c
JOIN dbo.ConventionalGasoline AS g           -- same matching rule as Query 1
  ON g.PriceDate = c.PriceDate
WHERE c.WtiPerBarrel IS NOT NULL
  AND g.GulfCoastPerGallon IS NOT NULL
GROUP BY YEAR(c.PriceDate)                   -- one result row per year
ORDER BY PriceYear;

/* Result (data through 2026-12-15): 41 rows. 2026 has the widest average spread,
   0.904, followed by 2022 at 0.689. Thinnest year: 1999, with 97 trading days. */
