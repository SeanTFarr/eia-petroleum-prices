/* =====================================================================
   05_price_anomalies.sql
   ---------------------------------------------------------------------
   Purpose : Investigate suspicious prices by comparing two fuels that
             should move together: heating oil and ultra-low-sulfur diesel,
             both priced at New York Harbor.
   Tables  : dbo.HeatingOil, dbo.UlsdDiesel
   Run     : Any time. Read-only.
   Date    : 2026-12-19

   The idea: a big jump only tells you where to look. If a closely related
   price moved the same way that day, the jump is more likely to be real.
   If only one of them moved, suspect an error.
   ===================================================================== */

USE eiaPetroleum;
GO

/* ---------------------------------------------------------------------
   Query 1: Is the November 2, 2022 heating oil dip real?
   ---------------------------------------------------------------------
   The CTE (WITH ...) calculates the daily changes first, so the outer query
   can filter by date. If we filtered first, LAG would have no prior day to
   look at for the first row.
   --------------------------------------------------------------------- */
WITH Compared AS (
    SELECT h.PriceDate,
           h.NyHarborPerGallon AS HeatingOil,
           d.NyHarborPerGallon AS Diesel,
           -- today's price minus the previous row's price (LAG looks back one row)
           h.NyHarborPerGallon - LAG(h.NyHarborPerGallon) OVER (ORDER BY h.PriceDate) AS HeatingOilChange,
           d.NyHarborPerGallon - LAG(d.NyHarborPerGallon) OVER (ORDER BY h.PriceDate) AS DieselChange,
           -- how much more diesel costs than heating oil that day
           d.NyHarborPerGallon - h.NyHarborPerGallon AS Gap
    FROM dbo.HeatingOil AS h
    JOIN dbo.UlsdDiesel AS d                 -- match the two fuels on the same date
      ON d.PriceDate = h.PriceDate
)
SELECT PriceDate, HeatingOil, Diesel, HeatingOilChange, DieselChange, Gap
FROM Compared
WHERE PriceDate BETWEEN '2022-10-31' AND '2022-11-04'   -- the days around the dip
ORDER BY PriceDate;

/* Result (2026-12-19): on 11/02 heating oil fell 0.519 and diesel fell 0.351;
   on 11/03 they rose 0.975 and 0.677.
   Conclusion: PROBABLY REAL, because both fuels dipped and rebounded together.
   UNCONFIRMED, because heating oil moved more than diesel, Gulf Coast diesel
   did not dip, and no independent price for that day was found. */


/* ---------------------------------------------------------------------
   Query 2: Days when diesel was much cheaper than heating oil
   ---------------------------------------------------------------------
   Diesel normally costs slightly more, so a clearly negative gap is unusual.
   No CTE needed here: we aren't using LAG, so WHERE can do the math directly.
   --------------------------------------------------------------------- */
SELECT h.PriceDate,
       h.NyHarborPerGallon AS HeatingOil,
       d.NyHarborPerGallon AS Diesel,
       d.NyHarborPerGallon - h.NyHarborPerGallon AS Gap
FROM dbo.HeatingOil AS h
JOIN dbo.UlsdDiesel AS d                     -- same date in both tables
  ON d.PriceDate = h.PriceDate
WHERE d.NyHarborPerGallon - h.NyHarborPerGallon < -0.10   -- more than 10 cents cheaper
ORDER BY Gap;                                -- most negative first

/* Result (2026-12-19): one row since the diesel series began in 2006.
     2022-10-19  heating oil 4.402, diesel 4.027, gap -0.375
   Conclusion: SUSPICIOUS, NOT PROVEN. Diesel was 4.734 the day before and 4.282
   the day after. We kept EIA's value because the right one is unknown. */
