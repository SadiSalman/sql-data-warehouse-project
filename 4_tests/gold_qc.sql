/*
===============================================================================
Quality Checks: Gold Layer
===============================================================================
Script Purpose:
    Validates data integrity, uniqueness, and referential connectivity across 
    the Gold layer Star Schema views (`dim_customers`, `dim_products`, and 
    `fact_sales`).

Checks Performed:
    - Uniqueness of surrogate keys in `gold.dim_customers` and `gold.dim_products`.
    - Referential integrity between `gold.fact_sales` and its dimension views.

Usage Notes:
    - Run these checks after executing `silver.load_silver` and creating Gold views.
    - All queries are expected to return 0 rows. Any returned rows indicate 
      data anomalies or broken joins that require investigation.
===============================================================================
*/

USE DWhouse;
GO

-- ============================================================================
-- 1. Checking 'gold.dim_customers'
-- ============================================================================
-- Verify uniqueness of surrogate key (customer_key)
-- Expectation: No results
SELECT 
    customer_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;
GO

-- ============================================================================
-- 2. Checking 'gold.dim_products'
-- ============================================================================
-- Verify uniqueness of surrogate key (product_key)
-- Expectation: No results
SELECT 
    product_key,
    COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;
GO

-- ============================================================================
-- 3. Checking 'gold.fact_sales'
-- ============================================================================
-- Verify Star Schema referential integrity between fact and dimension views
-- Expectation: No results
SELECT * 
FROM gold.fact_sales f
LEFT JOIN gold.dim_customers c
    ON c.customer_key = f.customer_key
LEFT JOIN gold.dim_products p
    ON p.product_key = f.product_key
WHERE p.product_key IS NULL 
   OR c.customer_key IS NULL;
GO