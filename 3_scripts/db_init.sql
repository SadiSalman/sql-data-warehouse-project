/*
===============================================================================
Create Database and Schemas
===============================================================================
Script Purpose:
    This script creates a new database named 'DWhouse' after checking if it 
    already exists. If the database exists, it is dropped and recreated. 
    Additionally, the script sets up three schemas within the database: 
    'bronze', 'silver', and 'gold'.

WARNING:
    Running this script will drop the entire 'DWhouse' database if it exists. 
    All data in the database will be permanently deleted. Proceed with caution 
    and ensure you have proper backups before running this script.
===============================================================================
*/

USE master;
GO

-- Drop and recreate the 'DWhouse' database if it already exists
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = 'DWhouse')
BEGIN
    ALTER DATABASE DWhouse SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE DWhouse;
END;
GO

-- Create the 'DWhouse' database
CREATE DATABASE DWhouse;
GO

-- Switch to the new database
USE DWhouse;
GO

-- Create Medallion Architecture schemas
CREATE SCHEMA bronze;
GO

CREATE SCHEMA silver;
GO

CREATE SCHEMA gold;
GO