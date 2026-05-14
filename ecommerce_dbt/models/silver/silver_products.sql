{{
    config(
        materialized = 'table',
        alias        = 'SILVER_PRODUCTS'
    )
}}


SELECT

    -- ── PRIMARY KEY ──────────────────────────────────────────
    PRODUCT_ID,

    -- ── NAME CLEANING ────────────────────────────────────────
    INITCAP(TRIM(PRODUCT_NAME))                 AS PRODUCT_NAME,
    NULLIF(TRIM(PRODUCT_DESCRIPTION), '')       AS PRODUCT_DESCRIPTION,

    -- ── CATEGORY STANDARDISATION ─────────────────────────────
    CASE
        WHEN UPPER(TRIM(CATEGORY)) = 'ELECTRONICS'  THEN 'ELECTRONICS'
        WHEN UPPER(TRIM(CATEGORY)) = 'ACCESSORIES'  THEN 'ACCESSORIES'
        ELSE INITCAP(TRIM(CATEGORY))
    END                                         AS CATEGORY,

    CASE
        WHEN UPPER(TRIM(SUB_CATEGORY)) = 'COMPUTERS'   THEN 'COMPUTERS'
        WHEN UPPER(TRIM(SUB_CATEGORY)) = 'PERIPHERALS' THEN 'PERIPHERALS'
        WHEN UPPER(TRIM(SUB_CATEGORY)) = 'NETWORKING'  THEN 'NETWORKING'
        ELSE INITCAP(TRIM(NULLIF(SUB_CATEGORY, '')))
    END                                         AS SUB_CATEGORY,

    -- ── BRAND STANDARDISATION ────────────────────────────────
    UPPER(TRIM(BRAND))                          AS BRAND,
    UPPER(TRIM(SKU))                            AS SKU,

    -- ── PRICE CLEANING ───────────────────────────────────────
    -- REMOVE CURRENCY SYMBOLS, CONVERT COMMA DECIMALS, CAST TO NUMERIC
    CASE
        WHEN UNIT_PRICE IS NULL OR TRIM(UNIT_PRICE) = '' THEN NULL
        ELSE TRY_TO_DECIMAL(
                REGEXP_REPLACE(
                    REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''),
                    ',', '.'
                ), 18, 2
             )
    END                                         AS UNIT_PRICE,

    -- REJECT NEGATIVE COST PRICES
    CASE
        WHEN COST_PRICE IS NULL OR TRIM(COST_PRICE) = '' THEN NULL
        WHEN TRY_TO_DECIMAL(
                REGEXP_REPLACE(TRIM(COST_PRICE), '[₹$A-Za-z ]', ''), 18, 2
             ) < 0 THEN NULL
        ELSE TRY_TO_DECIMAL(
                REGEXP_REPLACE(TRIM(COST_PRICE), '[₹$A-Za-z ]', ''), 18, 2
             )
    END                                         AS COST_PRICE,

    -- MARGIN % DERIVED COLUMN
    CASE
        WHEN TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2) > 0
         AND TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(COST_PRICE), '[₹$A-Za-z ]', ''), 18, 2) > 0
         AND TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2)
           > TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(COST_PRICE), '[₹$A-Za-z ]', ''), 18, 2)
        THEN ROUND(
            (TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2)
           - TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(COST_PRICE), '[₹$A-Za-z ]', ''), 18, 2))
           / TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(UNIT_PRICE), '[₹$A-Za-z ]', ''), 18, 2)
           * 100, 2)
        ELSE NULL
    END                                         AS MARGIN_PCT,

    -- ── STOCK QUANTITY CLEANING ───────────────────────────────
    -- REJECT NEGATIVE AND DECIMAL QUANTITIES
    CASE
        WHEN STOCK_QUANTITY IS NULL              THEN NULL
        WHEN TRY_TO_NUMBER(TRIM(STOCK_QUANTITY)) IS NULL THEN NULL
        WHEN TRY_TO_NUMBER(TRIM(STOCK_QUANTITY)) < 0    THEN NULL
        WHEN TRIM(STOCK_QUANTITY) LIKE '%.%'             THEN NULL
        ELSE TRY_TO_NUMBER(TRIM(STOCK_QUANTITY))
    END                                         AS STOCK_QUANTITY,

    -- ── WEIGHT CLEANING ──────────────────────────────────────
    -- CONVERT GRAMS TO KG, REMOVE UNITS
    CASE
        WHEN WEIGHT_KG IS NULL                       THEN NULL
        WHEN UPPER(TRIM(WEIGHT_KG)) LIKE '% G'
            THEN ROUND(TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(WEIGHT_KG), '[A-Za-z ]', ''), 18, 4) / 1000, 4)
        ELSE TRY_TO_DECIMAL(REGEXP_REPLACE(TRIM(WEIGHT_KG), '[A-Za-z ]', ''), 18, 4)
    END                                         AS WEIGHT_KG,

    -- ── IS_ACTIVE STANDARDISATION ────────────────────────────
    CASE
        WHEN UPPER(TRIM(IS_ACTIVE)) IN ('Y', '1', 'TRUE') THEN TRUE
        WHEN UPPER(TRIM(IS_ACTIVE)) IN ('N', '0', 'FALSE') THEN FALSE
        ELSE NULL
    END                                         AS IS_ACTIVE,

    -- ── DATE CLEANING ────────────────────────────────────────
    CASE
        WHEN TRY_TO_DATE(CREATED_DATE, 'YYYY-MM-DD')  IS NOT NULL THEN TRY_TO_DATE(CREATED_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(CREATED_DATE, 'DD/MM/YYYY')  IS NOT NULL THEN TRY_TO_DATE(CREATED_DATE, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(CREATED_DATE, 'DD-MON-YYYY') IS NOT NULL THEN TRY_TO_DATE(CREATED_DATE, 'DD-MON-YYYY')
        ELSE NULL
    END                                         AS CREATED_DATE,

    CASE
        WHEN TRY_TO_DATE(UPDATED_DATE, 'YYYY-MM-DD')  IS NOT NULL THEN TRY_TO_DATE(UPDATED_DATE, 'YYYY-MM-DD')
        WHEN TRY_TO_DATE(UPDATED_DATE, 'DD/MM/YYYY')  IS NOT NULL THEN TRY_TO_DATE(UPDATED_DATE, 'DD/MM/YYYY')
        WHEN TRY_TO_DATE(UPDATED_DATE, 'DD-MON-YYYY') IS NOT NULL THEN TRY_TO_DATE(UPDATED_DATE, 'DD-MON-YYYY')
        ELSE NULL
    END                                         AS UPDATED_DATE,

    UPPER(TRIM(SUPPLIER_ID))                    AS SUPPLIER_ID,

    -- ── AUDIT COLUMNS ────────────────────────────────────────
    SRC_FILE_NAME,
    RAW_LOAD_TIMESTAMP,
    RAW_BATCH_ID,
    CURRENT_TIMESTAMP()                         AS SILVER_LOAD_TIMESTAMP

FROM {{ source('BRONZE', 'BRONZE_PRODUCTS') }}
