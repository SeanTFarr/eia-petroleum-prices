/* =====================================================================
   08_spot_vs_pump.sql
   ---------------------------------------------------------------------
   Purpose : Compare spot (wholesale) gasoline prices with pump prices.
             Query 1: how much does the pump add to the spot price each year?
             Query 2: do pump prices rise faster than they fall?
   Tables  : dbo.RetailPrice (weekly pump prices)
             dbo.vSpotPrice  (daily spot prices)
   Run     : Run the WHOLE file at once. Both queries use the variables below.
             Read-only.
   Date    : 2026-12-19

   How the weeks are matched
   - EIA surveys stations on Mondays at 8:00 a.m., before that day's spot price
     is set. So each Monday's pump price is compared with the average spot price
     over the 7 days BEFORE it.
   - Starts in 2008, because the spot data has too many missing days before then.
   ===================================================================== */

USE eiaPetroleum;
GO

/* ---------------------------------------------------------------------
   Settings: change these two lines to switch areas
   ---------------------------------------------------------------------
   A variable can stand in for a VALUE, but not for a column or table name.
   That's why the queries use vSpotPrice, where the location is a value.
   EIA names pump areas and spot locations differently, so there are two.

   Pairs that work:   'Gulf Coast'     with 'US Gulf Coast'
                      'New York City'  with 'New York Harbor'

   A misspelled name gives an empty result, not an error.
   Don't add GO below this point: it would erase the variables.
   --------------------------------------------------------------------- */
DECLARE @PumpArea     varchar(40) = 'Gulf Coast';         -- RetailPrice.Area
DECLARE @SpotLocation varchar(30) = 'US Gulf Coast';      -- vSpotPrice.Location


/* ---------------------------------------------------------------------
   Query 1: Yearly markup (pump price minus spot price)
   ---------------------------------------------------------------------
   The markup includes taxes, distribution, and station costs, so it is NOT
   station profit.
   --------------------------------------------------------------------- */

-- One row per Monday, with the average spot price from the 7 days before it
WITH Weekly AS (
    SELECT r.PriceDate  AS PumpDate,
           r.Price      AS PumpPrice,
           AVG(s.Price) AS SpotAvg
    FROM dbo.RetailPrice AS r
    JOIN dbo.vSpotPrice AS s                              -- a RANGE join: one Monday matches several days
      ON s.PriceDate >= DATEADD(day, -7, r.PriceDate)     -- from the previous Monday...
     AND s.PriceDate <  r.PriceDate                       -- ...up to, but not including, this Monday
    WHERE r.Fuel = 'Gasoline' AND r.Grade = 'Regular'
      AND r.Area     = @PumpArea
      AND s.Product  = 'Conventional Gasoline'
      AND s.Location = @SpotLocation
      AND r.PriceDate >= '2008-01-01'
    GROUP BY r.PriceDate, r.Price                         -- collapse the matched days back to one row
)
SELECT @PumpArea      AS PumpArea,
       YEAR(PumpDate) AS PriceYear,
       COUNT(*)       AS Weeks,
       CAST(AVG(PumpPrice)           AS decimal(9,3)) AS AvgPump,
       CAST(AVG(SpotAvg)             AS decimal(9,3)) AS AvgSpot,
       CAST(AVG(PumpPrice - SpotAvg) AS decimal(9,3)) AS AvgMarkup
FROM Weekly
GROUP BY YEAR(PumpDate)                                   -- one result row per year
ORDER BY PriceYear;

/* Result for the Gulf Coast (data through 2026-12-14): 19 rows.
   AvgMarkup is between 0.568 and 0.658 in every year except:
     2020  0.723   spot fell suddenly and the pump followed slowly
     2026  0.434   spot jumped and the pump lagged behind */


/* ---------------------------------------------------------------------
   Query 2: Do pump prices rise faster than they fall?
   ---------------------------------------------------------------------
   For weeks when spot moved at least 5 cents: what share of the move had
   reached the pump by the next Monday, and 4 weeks after that?

   A CTE only lasts for one statement, so Weekly has to be defined again here.
   --------------------------------------------------------------------- */
WITH Weekly AS (                                          -- same as in Query 1
    SELECT r.PriceDate  AS PumpDate,
           r.Price      AS PumpPrice,
           AVG(s.Price) AS SpotAvg
    FROM dbo.RetailPrice AS r
    JOIN dbo.vSpotPrice AS s
      ON s.PriceDate >= DATEADD(day, -7, r.PriceDate)
     AND s.PriceDate <  r.PriceDate
    WHERE r.Fuel = 'Gasoline' AND r.Grade = 'Regular'
      AND r.Area     = @PumpArea
      AND s.Product  = 'Conventional Gasoline'
      AND s.Location = @SpotLocation
      AND r.PriceDate >= '2008-01-01'
    GROUP BY r.PriceDate, r.Price
),
-- Line up earlier and later weeks. LAG looks back, LEAD looks ahead.
Changes AS (
    SELECT PumpDate,
           SpotAvg   - LAG(SpotAvg)   OVER (ORDER BY PumpDate) AS SpotChange,
           PumpPrice - LAG(PumpPrice) OVER (ORDER BY PumpDate) AS PumpSameWeek,
           -- total change from the week before the move to 4 weeks after it
           LEAD(PumpPrice, 4) OVER (ORDER BY PumpDate) - LAG(PumpPrice) OVER (ORDER BY PumpDate) AS PumpAfter4,
           LEAD(SpotAvg, 4)   OVER (ORDER BY PumpDate) - LAG(SpotAvg)   OVER (ORDER BY PumpDate) AS SpotAfter4
    FROM Weekly
)
SELECT @PumpArea AS PumpArea,                             -- label the result with the area used
       CASE WHEN SpotChange > 0 THEN 'Spot rose' ELSE 'Spot fell' END AS Direction,
       COUNT(*) AS Weeks,
       CAST(100 * AVG(PumpSameWeek) / AVG(SpotChange) AS decimal(5,1)) AS PctSameWeek,
       CAST(100 * AVG(PumpAfter4)   / AVG(SpotAfter4) AS decimal(5,1)) AS PctAfter4
FROM Changes
WHERE ABS(SpotChange) >= 0.05                             -- ignore small moves under 5 cents
  AND PumpAfter4 IS NOT NULL                              -- the newest weeks have no "4 weeks later" yet
GROUP BY CASE WHEN SpotChange > 0 THEN 'Spot rose' ELSE 'Spot fell' END
ORDER BY Direction DESC;

/* Results (data through 2026-12-14):
     Area            Direction   Weeks   PctSameWeek   PctAfter4
     Gulf Coast      Spot rose     288      52.4          88.6
     Gulf Coast      Spot fell     258      42.1          91.4
     New York City   Spot rose     276      46.5          99.5
     New York City   Spot fell     250      35.1          87.4

   Conclusion for the Gulf Coast: pump prices rise faster than they fall, but the
   difference is gone by week 4.

   Caution: one week's spot move often runs into the next, which blurs these numbers.
   A regression that separates the weeks (run in Python on 2026-12-19, Gulf Coast
   only, not saved in this repo) found a larger early difference: 61% of an increase
   reached the pump by the first Monday, versus 23% of a decrease. The difference was
   statistically clear through week 2 and gone by week 4. New York was not checked
   this way. The data shows THAT this happens, not why. */
