/* =====================================================================
   09_create_pump_vs_spot_view.sql
   ---------------------------------------------------------------------
   Purpose : Create a view for Power BI that puts weekly pump prices next to
             spot prices. One row per Monday per market, from 2008 on.
   Tables  : dbo.vSpotPrice (daily spot), dbo.RetailPrice (weekly pump)
   Run     : After 03_create_view.sql and 07_create_retail_table.sql.
             Safe to run again.
   Date    : 2026-12-19

   Same matching rule as 08_spot_vs_pump.sql: each Monday's pump price is
   compared with the average spot price over the 7 days before it.

   Why it's written differently: 08 uses a range join, which took about 12
   seconds here. This version works out each spot date's Monday first, so the
   join is a simple equal match. It returned identical rows in under a second.

   In Power BI, use AVERAGE for the price columns, never SUM.
   ===================================================================== */

USE eiaPetroleum;
GO

CREATE OR ALTER VIEW dbo.vPumpVsSpot
AS
-- Step 1: average the spot prices for each week, labeled with the Monday they lead up to
WITH SpotByWeek AS (
    SELECT -- give spot and pump areas one shared name, so they can be matched
           CASE Location WHEN 'US Gulf Coast'   THEN 'Gulf Coast'
                         WHEN 'New York Harbor' THEN 'New York' END AS Market,
           -- The next Monday after PriceDate. 1900-01-01 was a Monday, so
           -- (days since then) % 7 is 0 for Monday, 1 for Tuesday, and so on.
           -- (% gives the remainder after dividing.)
           -- Adding 7 minus that number always lands on the following Monday.
           DATEADD(day, 7 - DATEDIFF(day, '19000101', PriceDate) % 7, PriceDate) AS PumpMonday,
           AVG(Price) AS SpotAvg,
           COUNT(*)   AS SpotDays            -- how many daily prices are in the average (usually 5)
    FROM dbo.vSpotPrice
    WHERE Product = 'Conventional Gasoline'
    GROUP BY Location,                       -- must repeat the calculation, not its alias
             DATEADD(day, 7 - DATEDIFF(day, '19000101', PriceDate) % 7, PriceDate)
),
-- Step 2: the pump prices for the same two markets
Pump AS (
    SELECT CASE Area WHEN 'New York City' THEN 'New York' ELSE Area END AS Market,
           PriceDate,
           Price
    FROM dbo.RetailPrice
    WHERE Fuel = 'Gasoline' AND Grade = 'Regular'
      AND Area IN ('Gulf Coast', 'New York City')
      AND PriceDate >= '2008-01-01'          -- spot data has too many gaps before this
)
-- Step 3: match them on market and Monday
SELECT p.PriceDate,
       p.Market,
       p.Price                                  AS PumpPrice,
       CAST(w.SpotAvg           AS decimal(9,4)) AS SpotAvg,
       CAST(p.Price - w.SpotAvg AS decimal(9,4)) AS Markup,   -- includes taxes, so not station profit
       w.SpotDays
FROM Pump AS p
JOIN SpotByWeek AS w
  ON w.Market     = p.Market
 AND w.PumpMonday = p.PriceDate;             -- a plain equal match, which is why it's fast
GO

/* Check: average markup by year. Compare these with your Power BI visual. */
SELECT YEAR(PriceDate) AS PriceYear,
       Market,
       COUNT(*)                           AS Weeks,
       CAST(AVG(Markup) AS decimal(9,3)) AS AvgMarkup
FROM dbo.vPumpVsSpot
GROUP BY YEAR(PriceDate), Market             -- one row per year per market
ORDER BY PriceYear, Market;

/* Expected (data through 2026-12-14): 38 rows. For example:
     2020   Gulf Coast 0.723   New York 1.000
     2025   Gulf Coast 0.658   New York 0.970
     2026   Gulf Coast 0.434   New York 0.919
   A value can differ from 08_spot_vs_pump.sql by 0.001 because of rounding. */
