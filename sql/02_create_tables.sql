/* =====================================================================
   02_create_tables.sql
   ---------------------------------------------------------------------
   Purpose : Create one table per data tab in the EIA workbook, plus an
             empty staging copy of each.
   Source  : https://www.eia.gov/dnav/pet/xls/PET_PRI_SPT_S1_D.xls
   Run     : Once, after 01_create_database.sql. Safe to run again: existing
             tables (and their data) are left alone.
   Date    : 2026-12-19

   Design choices
   - Grain (what one row means): one row per trading date.
   - PriceDate is the PRIMARY KEY, so SQL Server itself blocks duplicate dates.
   - DATE, not DATETIME: these are daily prices with no time of day.
   - DECIMAL(9,3), not FLOAT: decimal stores 2.256 exactly; float stores a close
     approximation. (9,3) = up to 9 digits in total, 3 of them after the decimal point.
   - Price columns allow NULL: a blank means "no price published", NOT zero.
     Storing 0 would drag down every average.
   - No rule that price must be above 0: WTI really was -36.98 on 2020-04-20.
   - The comment beside each column is EIA's own ID for that series ("Sourcekey").
   ===================================================================== */

USE eiaPetroleum;
GO

-- Tab "Data 1": dollars per BARREL (every other table is per GALLON; 1 barrel = 42 gallons)
IF OBJECT_ID(N'dbo.CrudeOil') IS NULL
CREATE TABLE dbo.CrudeOil (
    PriceDate        date         NOT NULL CONSTRAINT PK_CrudeOil PRIMARY KEY,
    WtiPerBarrel     decimal(9,3) NULL,      -- RWTC  : West Texas Intermediate, Cushing OK
    BrentPerBarrel   decimal(9,3) NULL       -- RBRTE : Brent, Europe (starts 1987)
);

-- Tab "Data 2"
IF OBJECT_ID(N'dbo.ConventionalGasoline') IS NULL
CREATE TABLE dbo.ConventionalGasoline (
    PriceDate           date         NOT NULL CONSTRAINT PK_ConventionalGasoline PRIMARY KEY,
    NyHarborPerGallon   decimal(9,3) NULL,   -- EER_EPMRU_PF4_Y35NY_DPG
    GulfCoastPerGallon  decimal(9,3) NULL    -- EER_EPMRU_PF4_RGC_DPG
);

-- Tab "Data 3": RBOB = the base gasoline that ethanol is blended into
IF OBJECT_ID(N'dbo.RbobGasoline') IS NULL
CREATE TABLE dbo.RbobGasoline (
    PriceDate            date         NOT NULL CONSTRAINT PK_RbobGasoline PRIMARY KEY,
    LosAngelesPerGallon  decimal(9,3) NULL   -- EER_EPMRR_PF4_Y05LA_DPG
);

-- Tab "Data 4"
IF OBJECT_ID(N'dbo.HeatingOil') IS NULL
CREATE TABLE dbo.HeatingOil (
    PriceDate          date         NOT NULL CONSTRAINT PK_HeatingOil PRIMARY KEY,
    NyHarborPerGallon  decimal(9,3) NULL     -- EER_EPD2F_PF4_Y35NY_DPG
);

-- Tab "Data 5": ULSD = ultra-low-sulfur diesel
IF OBJECT_ID(N'dbo.UlsdDiesel') IS NULL
CREATE TABLE dbo.UlsdDiesel (
    PriceDate            date         NOT NULL CONSTRAINT PK_UlsdDiesel PRIMARY KEY,
    NyHarborPerGallon    decimal(9,3) NULL,  -- EER_EPD2DXL0_PF4_Y35NY_DPG (starts 2006)
    GulfCoastPerGallon   decimal(9,3) NULL,  -- EER_EPD2DXL0_PF4_RGC_DPG   (starts 2006)
    LosAngelesPerGallon  decimal(9,3) NULL   -- EER_EPD2DC_PF4_Y05LA_DPG   (CARB diesel, starts 1996)
);

-- Tab "Data 6"
IF OBJECT_ID(N'dbo.JetFuel') IS NULL
CREATE TABLE dbo.JetFuel (
    PriceDate           date         NOT NULL CONSTRAINT PK_JetFuel PRIMARY KEY,
    GulfCoastPerGallon  decimal(9,3) NULL    -- EER_EPJK_PF4_RGC_DPG
);

-- Tab "Data 7"
IF OBJECT_ID(N'dbo.Propane') IS NULL
CREATE TABLE dbo.Propane (
    PriceDate             date         NOT NULL CONSTRAINT PK_Propane PRIMARY KEY,
    MontBelvieuPerGallon  decimal(9,3) NULL  -- EER_EPLLPA_PF4_Y44MB_DPG
);
GO

/* ---------------------------------------------------------------------
   Staging copies
   ---------------------------------------------------------------------
   SELECT ... INTO creates a NEW table with the same columns as the SELECT.
   WHERE 1 = 0 is never true, so we copy the structure and no rows.
   The primary key is not copied. That's fine here: the load script checks
   for duplicate dates, and the dbo primary key would reject any that got through.
   --------------------------------------------------------------------- */
IF OBJECT_ID(N'stg.CrudeOil')             IS NULL SELECT * INTO stg.CrudeOil             FROM dbo.CrudeOil             WHERE 1 = 0;
IF OBJECT_ID(N'stg.ConventionalGasoline') IS NULL SELECT * INTO stg.ConventionalGasoline FROM dbo.ConventionalGasoline WHERE 1 = 0;
IF OBJECT_ID(N'stg.RbobGasoline')         IS NULL SELECT * INTO stg.RbobGasoline         FROM dbo.RbobGasoline         WHERE 1 = 0;
IF OBJECT_ID(N'stg.HeatingOil')           IS NULL SELECT * INTO stg.HeatingOil           FROM dbo.HeatingOil           WHERE 1 = 0;
IF OBJECT_ID(N'stg.UlsdDiesel')           IS NULL SELECT * INTO stg.UlsdDiesel           FROM dbo.UlsdDiesel           WHERE 1 = 0;
IF OBJECT_ID(N'stg.JetFuel')              IS NULL SELECT * INTO stg.JetFuel              FROM dbo.JetFuel              WHERE 1 = 0;
IF OBJECT_ID(N'stg.Propane')              IS NULL SELECT * INTO stg.Propane              FROM dbo.Propane              WHERE 1 = 0;
GO
