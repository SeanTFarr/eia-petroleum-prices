/* =====================================================================
   03_create_view.sql
   ---------------------------------------------------------------------
   Purpose : Stack all 11 price series into one long list, which is the
             easiest shape for Power BI (one Price column, with Product and
             Location to slice by).
   Tables  : the 7 dbo price tables
   Run     : After 02_create_tables.sql. Safe to run again.
   Date    : 2026-12-19

   WIDE vs LONG
     Wide (the tables): one row per date, one column per location.
     Long (this view) : one row per date PER SERIES.
   A view stores the query, not the data, so it is always up to date.

   Watch the Unit column: crude is per barrel, everything else per gallon.
   Never average or sum Price across different units.
   ===================================================================== */

USE eiaPetroleum;
GO

-- CREATE OR ALTER = create it if it's missing, otherwise replace the definition.
CREATE OR ALTER VIEW dbo.vSpotPrice
AS
/* Column names and types come from the first SELECT, so its text columns are
   CAST to a set length. UNION ALL (not UNION) keeps every row and skips the
   cost of looking for duplicates; there can't be any, because each SELECT has
   its own Product + Location.
   WHERE ... IS NOT NULL drops dates when that series had no published price. */
SELECT PriceDate,
       CAST('Crude Oil'      AS varchar(30)) AS Product,
       CAST('WTI Cushing OK' AS varchar(30)) AS Location,
       CAST('Barrel'         AS varchar(10)) AS Unit,
       WtiPerBarrel                          AS Price
FROM dbo.CrudeOil
WHERE WtiPerBarrel IS NOT NULL
UNION ALL
SELECT PriceDate, 'Crude Oil', 'Brent Europe', 'Barrel', BrentPerBarrel
FROM dbo.CrudeOil
WHERE BrentPerBarrel IS NOT NULL
UNION ALL
SELECT PriceDate, 'Conventional Gasoline', 'New York Harbor', 'Gallon', NyHarborPerGallon
FROM dbo.ConventionalGasoline
WHERE NyHarborPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'Conventional Gasoline', 'US Gulf Coast', 'Gallon', GulfCoastPerGallon
FROM dbo.ConventionalGasoline
WHERE GulfCoastPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'RBOB Gasoline', 'Los Angeles', 'Gallon', LosAngelesPerGallon
FROM dbo.RbobGasoline
WHERE LosAngelesPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'Heating Oil', 'New York Harbor', 'Gallon', NyHarborPerGallon
FROM dbo.HeatingOil
WHERE NyHarborPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'ULSD Diesel', 'New York Harbor', 'Gallon', NyHarborPerGallon
FROM dbo.UlsdDiesel
WHERE NyHarborPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'ULSD Diesel', 'US Gulf Coast', 'Gallon', GulfCoastPerGallon
FROM dbo.UlsdDiesel
WHERE GulfCoastPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'ULSD Diesel', 'Los Angeles', 'Gallon', LosAngelesPerGallon
FROM dbo.UlsdDiesel
WHERE LosAngelesPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'Jet Fuel', 'US Gulf Coast', 'Gallon', GulfCoastPerGallon
FROM dbo.JetFuel
WHERE GulfCoastPerGallon IS NOT NULL
UNION ALL
SELECT PriceDate, 'Propane', 'Mont Belvieu TX', 'Gallon', MontBelvieuPerGallon
FROM dbo.Propane
WHERE MontBelvieuPerGallon IS NOT NULL;
GO
