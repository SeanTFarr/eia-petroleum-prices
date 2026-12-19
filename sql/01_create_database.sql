/* =====================================================================
   01_create_database.sql
   ---------------------------------------------------------------------
   Purpose : Create the eiaPetroleum database and a "stg" (staging) schema.
   Run     : Once, before any other script. Safe to run again, because each
             step first checks whether the object already exists.
   Date    : 2026-12-19
   ===================================================================== */

USE master;                                  -- you can't create a database from inside itself
GO

-- DB_ID() returns NULL when no database has that name, so this only creates it once.
IF DB_ID(N'eiaPetroleum') IS NULL
    CREATE DATABASE eiaPetroleum;
GO

/* Recovery model controls how much history the transaction log keeps.
   FULL   = can restore to any point in time, but the log keeps growing until you back it up.
   SIMPLE = log space is reused automatically.
   SIMPLE fits here: all of this data can be downloaded from EIA again. */
ALTER DATABASE eiaPetroleum SET RECOVERY SIMPLE;
GO

USE eiaPetroleum;
GO

/* A schema is like a folder for tables. We use two:
     dbo = the finished tables you query
     stg = staging: a holding area where new data lands before it is merged into dbo
   CREATE SCHEMA must be the only statement in its batch. Wrapping it in EXEC()
   gives it a batch of its own, which lets us put an IF in front of it. */
IF SCHEMA_ID(N'stg') IS NULL
    EXEC (N'CREATE SCHEMA stg');
GO
