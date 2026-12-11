```markdown
# SQL Data Warehouse Project (`DWhouse`)

[![SQL Server](https://img.shields.io/badge/Database-SQL%20Server%20(T--SQL)-CC2927?style=for-the-badge&logo=microsoftsqlserver&logoColor=white)](https://www.microsoft.com/en-us/sql-server)
[![Architecture](https://img.shields.io/badge/Architecture-Medallion%20(Bronze%20%7C%20Silver%20%7C%20Gold)-0078D4?style=for-the-badge)](#2-system-architecture)
[![Data Model](https://img.shields.io/badge/Data%20Model-Star%20Schema-2EA44F?style=for-the-badge)](#3-data-modeling--star-schema-gold-layer)

An end-to-end modern data warehousing and ETL pipeline built in **Microsoft SQL Server (`T-SQL`)** using the **Medallion Architecture** (`Bronze` → `Silver` → `Gold`). This project integrates raw CSV extracts from **CRM** (Customer Relationship Management) and **ERP** (Enterprise Resource Planning) source systems into a cleansed, conformed **Star Schema** ready for business intelligence and analytical reporting.

---

## Table of Contents
1. [Project Overview](#1-project-overview)
2. [System Architecture](#2-system-architecture)
3. [Data Modeling & Star Schema (Gold Layer)](#3-data-modeling--star-schema-gold-layer)
4. [ETL Pipeline & Transformation Rules](#4-etl-pipeline--transformation-rules)
5. [Repository Structure](#5-repository-structure)
6. [Getting Started & Deployment](#6-getting-started--deployment)
7. [Data Quality & Validation Suite](#7-data-quality--validation-suite)
8. [Sample Analytical Queries](#8-sample-analytical-queries)

---

## 1. Project Overview

Operational enterprise data is typically fragmented across separate platforms—such as customer accounts, product catalogs, and order line items in a CRM system alongside demographics, geographic codes, and category hierarchies in an ERP system. This data warehouse unifies both sources through three progressive stages:

* **Bronze Layer (`bronze` schema):** Raw 1:1 ingestion of CRM and ERP CSV files into staging tables via high-throughput `BULK INSERT` procedures.
* **Silver Layer (`silver` schema):** Cleansed, deduplicated, and standardized relational tables with `dwh_create_date` audit metadata, resolved business calculation errors, and Slowly Changing Dimension (SCD Type 2) product validity windows.
* **Gold Layer (`gold` schema):** Business-ready dimensional **Star Schema** (`dim_customers`, `dim_products`, `fact_sales`) exposed as SQL views with deterministic surrogate keys.

---

## 2. System Architecture

```mermaid
flowchart LR
    subgraph Sources ["Source Systems (CSV)"]
        CRM1["cust_info.csv"]
        CRM2["prd_info.csv"]
        CRM3["sales_details.csv"]
        ERP1["CUST_AZ12.csv"]
        ERP2["LOC_A101.csv"]
        ERP3["PX_CAT_G1V2.csv"]
    end

    subgraph Bronze ["Bronze Layer (Raw Ingestion)"]
        B1["bronze.crm_cust_info"]
        B2["bronze.crm_prd_info"]
        B3["bronze.crm_sales_details"]
        B4["bronze.erp_cust_az12"]
        B5["bronze.erp_loc_a101"]
        B6["bronze.erp_px_cat_g1v2"]
    end

    subgraph Silver ["Silver Layer (Cleansed & Standardized)"]
        S1["silver.crm_cust_info"]
        S2["silver.crm_prd_info"]
        S3["silver.crm_sales_details"]
        S4["silver.erp_cust_az12"]
        S5["silver.erp_loc_a101"]
        S6["silver.erp_px_cat_g1v2"]
    end

    subgraph Gold ["Gold Layer (Star Schema Views)"]
        G1["gold.dim_customers"]
        G2["gold.dim_products"]
        G3["gold.fact_sales"]
    end

    CRM1 --> B1 --> S1 --> G1
    ERP1 --> B4 --> S4 --> G1
    ERP2 --> B5 --> S5 --> G1

    CRM2 --> B2 --> S2 --> G2
    ERP3 --> B6 --> S6 --> G2

    CRM3 --> B3 --> S3 --> G3
    G1 --> G3
    G2 --> G3

```

| Layer | Schema | Object Type | Design & Processing Role |
| --- | --- | --- | --- |
| **Bronze** | `bronze` | Tables | Exact 1:1 mirror of source CSV schemas. Loaded via `TRUNCATE` + `BULK INSERT` for fast, idempotent full refreshes without transformation overhead. |
| **Silver** | `silver` | Tables | Cleansed, standardized, and conformed data enriched with `dwh_create_date` audit timestamps. Resolves nulls, duplicates, malformed dates, and code mismatches. |
| **Gold** | `gold` | Views | Analytics-ready **Star Schema** (`dim_customers`, `dim_products`, `fact_sales`) joining CRM and ERP entities with generated surrogate keys. |

---

## 3. Data Modeling & Star Schema (Gold Layer)

The Gold layer models sales transactions at line-item grain (`gold.fact_sales`) linked to conformed master dimensions (`gold.dim_customers` and `gold.dim_products`).

```mermaid
erDiagram
    FACT_SALES {
        nvarchar order_number
        bigint product_key FK
        bigint customer_key FK
        date order_date
        date shipping_date
        date due_date
        int sales_amount
        int quantity
        int price
    }

    DIM_CUSTOMERS {
        bigint customer_key PK
        int customer_id
        nvarchar customer_number
        nvarchar first_name
        nvarchar last_name
        nvarchar country
        nvarchar marital_status
        nvarchar gender
        date birthdate
        date create_date
    }

    DIM_PRODUCTS {
        bigint product_key PK
        int product_id
        nvarchar product_number
        nvarchar product_name
        nvarchar category_id
        nvarchar category
        nvarchar subcategory
        nvarchar maintenance
        int cost
        nvarchar product_line
        date start_date
    }

    DIM_CUSTOMERS ||--o{ FACT_SALES : "places"
    DIM_PRODUCTS ||--o{ FACT_SALES : "included in"

```

### Gold View Specifications

1. **`gold.fact_sales` (Fact View)**
* **Grain:** One row per sales order line item.
* **Surrogate Foreign Keys:** Joins `silver.crm_sales_details` with `gold.dim_products` (`product_key`) and `gold.dim_customers` (`customer_key`).
* **Measures:** `sales_amount`, `quantity`, `price`.
* **Date Attributes:** `order_date`, `shipping_date`, `due_date`.


2. **`gold.dim_customers` (Dimension View)**
* **Sources:** `silver.crm_cust_info` left-joined with `silver.erp_cust_az12` (demographics) and `silver.erp_loc_a101` (country).
* **Master Data Precedence:** Prioritizes CRM as the primary system of record for `gender`, falling back to ERP (`gen`) only when CRM reports `'n/a'`.


3. **`gold.dim_products` (Dimension View)**
* **Sources:** `silver.crm_prd_info` left-joined with `silver.erp_px_cat_g1v2` on `cat_id = id`.
* **Current-State Filtering:** Filters `WHERE prd_end_dt IS NULL` to expose only active product versions and exclude historical SCD Type 2 rows.



---

## 4. ETL Pipeline & Transformation Rules

### Stage 1: Source → Bronze (`EXEC bronze.load_bronze`)

* Performs idempotent full reloads using `TRUNCATE TABLE` followed by `BULK INSERT ... WITH (FIRSTROW = 2, FIELDTERMINATOR = ',', TABLOCK)`.
* Ingests raw integer dates (`YYYYMMDD`) in `bronze.crm_sales_details` as `INT` so invalid zero values (`0`) do not fail bulk ingestion.
* Logs per-table and total batch load durations in seconds with `TRY...CATCH` error reporting.

### Stage 2: Bronze → Silver (`EXEC silver.load_silver`)

| Target Table | Cleansing & Standardization Logic |
| --- | --- |
| **`silver.crm_cust_info`** | • **Deduplication:** Ranks duplicate `cst_id` rows via `ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC)` and retains `flag_last = 1` (excluding `NULL` IDs).<br>

<br>• **String Trimming:** Applies `TRIM()` to `cst_firstname` and `cst_lastname`.<br>

<br>• **Code Mapping:** Normalizes `cst_marital_status` (`S` → `Single`, `M` → `Married`, else `n/a`) and `cst_gndr` (`F` → `Female`, `M` → `Male`, else `n/a`). |
| **`silver.crm_prd_info`** | • **Composite Key Parsing:** Extracts `cat_id` (`REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_')`) for ERP category joins and `prd_key` (`SUBSTRING(prd_key, 7, LEN(prd_key))`) for sales joins.<br>

<br>• **Null Handling:** Replaces `NULL` `prd_cost` values with `0`.<br>

<br>• **Code Mapping:** Normalizes `prd_line` (`M` → `Mountain`, `R` → `Road`, `S` → `Other Sales`, `T` → `Touring`, else `n/a`).<br>

<br>• **SCD Type 2 Windows:** Computes `prd_end_dt` as one day before the next version's `prd_start_dt` using `LEAD()`. |
| **`silver.crm_sales_details`** | • **Date Validation:** Checks `!= 0` and `LEN = 8` on raw `YYYYMMDD` integers before casting `sls_order_dt`, `sls_ship_dt`, and `sls_due_dt` to `DATE`.<br>

<br>• **Sales Reconciliation:** Recalculates `sls_sales = sls_quantity * ABS(sls_price)` when `sls_sales` is `NULL`, `<= 0`, or inconsistent with `quantity * price`.<br>

<br>• **Price Derivation:** Derives `sls_price = sls_sales / NULLIF(sls_quantity, 0)` when `sls_price` is missing or `<= 0`. |
| **`silver.erp_cust_az12`** | • **Key Alignment:** Strips legacy `'NAS'` prefix from `cid` to match CRM `cst_key`.<br>

<br>• **Outlier Filtering:** Sets invalid future birthdates (`bdate > GETDATE()`) to `NULL`.<br>

<br>• **Code Mapping:** Normalizes `gen` (`F`/`FEMALE` → `Female`, `M`/`MALE` → `Male`, else `n/a`). |
| **`silver.erp_loc_a101`** | • **Key Alignment:** Strips hyphens (`REPLACE(cid, '-', '')`) to match CRM `cst_key`.<br>

<br>• **Country Standardization:** Maps `DE` → `Germany`, `US`/`USA` → `United States`, and blanks/`NULL` → `n/a`. |
| **`silver.erp_px_cat_g1v2`** | • Direct 1:1 load of clean reference categories, subcategories, and maintenance flags with `dwh_create_date` audit metadata. |

---

## 5. Repository Structure

```text
sql-data-warehouse-project/
├── datasets/
│   ├── source_crm/
│   │   ├── cust_info.csv              # Raw CRM customer master records
│   │   ├── prd_info.csv               # Raw CRM product catalog & historical pricing
│   │   └── sales_details.csv          # Raw CRM order line-item transactions
│   └── source_erp/
│       ├── CUST_AZ12.csv              # Raw ERP customer birthdates & gender
│       ├── LOC_A101.csv               # Raw ERP customer country codes
│       └── PX_CAT_G1V2.csv            # Raw ERP product category & maintenance lookup
├── scripts/
│   ├── init_database.sql              # Drops/recreates DWhouse and bronze/silver/gold schemas
│   ├── bronze/
│   │   ├── ddl_bronze.sql             # Creates raw Bronze tables
│   │   └── proc_load_bronze.sql       # Stored procedure: bronze.load_bronze
│   ├── silver/
│   │   ├── ddl_silver.sql             # Creates cleansed Silver tables + audit columns
│   │   └── proc_load_silver.sql       # Stored procedure: silver.load_silver
│   └── gold/
│       └── ddl_gold.sql               # Creates Star Schema views (dimensions & fact)
├── tests/
│   ├── quality_checks_silver.sql      # Validation checks for Silver layer tables
│   └── quality_checks_gold.sql        # Surrogate key & referential checks for Gold views
└── README.md

```

---

## 6. Getting Started & Deployment

### Prerequisites

* **Microsoft SQL Server** (2019 or later recommended)
* **SQL Server Management Studio (SSMS)** or **Azure Data Studio**
* Local folder read permissions granted to the SQL Server service account for `datasets/`.

### Step-by-Step Execution

1. **Clone the Repository**
```bash
git clone [https://github.com/SadiSalman/sql-data-warehouse-project.git](https://github.com/SadiSalman/sql-data-warehouse-project.git)
cd sql-data-warehouse-project

```


2. **Initialize Database & Schemas**
* Run `scripts/init_database.sql` in SSMS to create `DWhouse` and the `bronze`, `silver`, and `gold` schemas. *(Warning: Drops and recreates `DWhouse` if it already exists.)*


3. **Create & Load Bronze Layer**
* Update the file paths in `scripts/bronze/proc_load_bronze.sql` if your `datasets/` folder resides in a different directory.
* Run `scripts/bronze/ddl_bronze.sql`, then `scripts/bronze/proc_load_bronze.sql`, and execute:
```sql
EXEC bronze.load_bronze;

```




4. **Create & Load Silver Layer**
* Run `scripts/silver/ddl_silver.sql`, then `scripts/silver/proc_load_silver.sql`, and execute:
```sql
EXEC silver.load_silver;

```




5. **Create Gold Star Schema Views**
* Run `scripts/gold/ddl_gold.sql` to create `gold.dim_customers`, `gold.dim_products`, and `gold.fact_sales`.



---

## 7. Data Quality & Validation Suite

Run the quality check scripts in `tests/` after executing the ETL procedures. Every validation query below should return **0 rows**:

```sql
-- 1. Check uniqueness of surrogate keys in Gold Dimensions
SELECT customer_key, COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;

SELECT product_key, COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;

-- 2. Check Star Schema referential integrity between Fact and Dimensions
SELECT *
FROM gold.fact_sales f
LEFT JOIN gold.dim_customers c ON c.customer_key = f.customer_key
LEFT JOIN gold.dim_products p  ON p.product_key = f.product_key
WHERE p.product_key IS NULL
   OR c.customer_key IS NULL;

-- 3. Check sales calculation integrity in Silver layer
SELECT *
FROM silver.crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales IS NULL OR sls_quantity IS NULL OR sls_price IS NULL
   OR sls_sales <= 0 OR sls_quantity <= 0 OR sls_price <= 0;

```

---

## 8. Sample Analytical Queries

Once deployed, query the Gold views directly for reporting and KPI analysis:

```sql
-- Total Revenue, Orders, and Units Sold by Country and Product Category
SELECT
    c.country,
    p.category,
    p.subcategory,
    COUNT(DISTINCT f.order_number) AS total_orders,
    SUM(f.quantity)                AS total_units_sold,
    SUM(f.sales_amount)            AS total_revenue
FROM gold.fact_sales f
LEFT JOIN gold.dim_customers c ON f.customer_key = c.customer_key
LEFT JOIN gold.dim_products p  ON f.product_key = p.product_key
GROUP BY c.country, p.category, p.subcategory
ORDER BY total_revenue DESC;

```

---

## Author

**Sadi Salman**

GitHub: [@SadiSalman](https://www.google.com/search?q=https://github.com/SadiSalman)

```

```