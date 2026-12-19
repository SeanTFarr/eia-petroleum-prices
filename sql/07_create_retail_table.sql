/* =====================================================================
   07_create_retail_table.sql
   ---------------------------------------------------------------------
   Purpose : Create the table for weekly RETAIL (pump) prices, plus an
             empty staging copy of it.
   Source  : EIA weekly retail price files (addresses are in python/load_retail.py)
   Run     : Once. Safe to run again: an existing table is left alone.
   Date    : 2026-12-19

   How this differs from the spot price tables
   - Spot prices are wholesale, daily, and before tax.
     Retail prices are what drivers pay, weekly (Mondays), and include taxes.
   - This table is LONG: one row per date per series, with one Price column.
     42 series would need 42 columns in a wide table.
   - Price is NOT NULL: a week with no price has no row.

   WATCH OUT: areas overlap. The U.S. includes every region, the East Coast
   includes New England, and so on. Always filter to the areas and grade you
   want. Averaging the whole Price column gives a meaningless number.
   ===================================================================== */

USE eiaPetroleum;
GO

IF OBJECT_ID(N'dbo.RetailPrice') IS NULL
CREATE TABLE dbo.RetailPrice (
    PriceDate  date         NOT NULL,        -- the Monday EIA surveyed stations
    Fuel       varchar(10)  NOT NULL,        -- Gasoline or Diesel
    Grade      varchar(10)  NOT NULL,        -- Regular, Midgrade, Premium; N/A for diesel
    AreaType   varchar(10)  NOT NULL,        -- U.S., Region, State or City
    Area       varchar(40)  NOT NULL,        -- e.g. Gulf Coast, Texas, Houston
    Price      decimal(9,3) NOT NULL,        -- dollars per gallon, including taxes

    -- A composite key: no single column is unique, but this combination is.
    -- It stops the same week being loaded twice for the same series.
    CONSTRAINT PK_RetailPrice PRIMARY KEY (Fuel, Grade, Area, PriceDate)
);
GO

-- Staging copy: WHERE 1 = 0 copies the columns and no rows (same trick as 02_create_tables.sql)
IF OBJECT_ID(N'stg.RetailPrice') IS NULL
    SELECT * INTO stg.RetailPrice FROM dbo.RetailPrice WHERE 1 = 0;
GO
